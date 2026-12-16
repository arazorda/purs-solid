import { spawn } from "node:child_process";
import { readdir, readFile } from "node:fs/promises";
import { join } from "node:path";
import { env } from "node:process";
import { checks, freePort, launch, rootDir, run, watchProblems } from "../support.mjs";

const { expect, report } = checks("start-mode");
const host = join(rootDir, "examples", "src", "StartMode", "Host");
const dist = join(host, "dist");
run("vite", ["build", "--config", join(host, "vite.config.mjs"), "--logLevel", "warn"]);

const assets = join(dist, "client", "assets");
const clientFiles = (await readdir(assets)).filter((f) => f.endsWith(".js"));
const clientCode = (await Promise.all(clientFiles.map((f) => readFile(join(assets, f), "utf8")))).join("\n");
expect("server module code is not in the client bundle", clientCode.includes("nowhere"), false);
expect("middleware is not in the client bundle", clientCode.includes("x-middleware"), false);
expect("a lazy component is its own chunk", clientFiles.some((f) => f.startsWith("Examples.StartMode.Footer-")), true);

const port = await freePort();
const server = spawn("node", [join(dist, "server", "node.js")], { env: { ...env, PORT: String(port) }, stdio: "ignore" });
const origin = `http://127.0.0.1:${port}`;
for (let i = 0; i < 50; i += 1) {
  try {
    await fetch(origin);
    break;
  } catch {
    await new Promise((resolve) => setTimeout(resolve, 100));
  }
}

const browser = await launch();
try {
  const page = await fetch(origin);
  expect("middleware header", page.headers.get("x-middleware"), "purs-solid");
  const html = await page.text();
  expect("server-rendered greeting", html.includes("hello page, from the server"), true);
  expect("server-rendered lazy component", html.includes("loaded lazily"), true);
  expect("the page preloads the lazy component's chunk", /Examples\.StartMode\.Footer-[\w-]+\.js/.test(html), true);

  const tab = await browser.newPage();
  const problems = watchProblems(tab);
  const serverCalls = [];
  tab.on("request", (request) => {
    if (request.url().includes("/_server")) serverCalls.push(request.url());
  });
  await tab.goto(origin, { waitUntil: "networkidle" });
  expect("hydrated greeting", await tab.textContent("#greeting"), "hello page, from the server");
  expect("no server call during hydration", serverCalls.length, 0);
  expect("hydrated lazy component", await tab.textContent("#footer"), "loaded lazily");
  await tab.click("#ask");
  await tab.waitForFunction(() => document.querySelector("#reply").textContent !== "not asked", null, { timeout: 5000 });
  expect("server function reply", await tab.textContent("#reply"), "hello button, from the server");
  expect("one server call for the click", serverCalls.length, 1);
  expect("no retry before failure", await tab.locator("#retry").count(), 0);
  const attempts = [];
  let releaseResponse;
  const held = new Promise((resolve) => { releaseResponse = resolve; });
  await tab.route("**/_server**", async (route) => {
    const request = route.request();
    attempts.push([request.method(), request.postData()]);
    if (attempts.length <= 2) {
      // The server completed its work, but the first response was lost.
      await route.fetch();
      if (attempts.length === 1) await held;
      await route.fulfill({ contentType: "application/json", body: "null" });
    } else await route.continue();
  });
  await tab.click("#ticket");
  await tab.waitForSelector("#ticket:disabled", { timeout: 5000 });
  expect("pending view", await tab.textContent("#status"), "Issuing…");
  expect("no retry while pending", await tab.locator("#retry").count(), 0);
  releaseResponse();
  await tab.waitForSelector("#retry", { timeout: 5000 });
  const old = await tab.$("#retry");
  await old.click();
  await tab.waitForFunction((button) => document.querySelector("#retry") && !button.isConnected, old, { timeout: 5000 });
  // A retained handler from attempt one must not start attempt three.
  await old.evaluate((button) => {
    document.body.append(button);
    button.click();
    button.remove();
  });
  await tab.waitForLoadState("networkidle");
  expect("stale retry ignored after a second failure", attempts.length, 2);
  await tab.click("#retry");
  await tab.waitForFunction(() => document.querySelector("#status")?.textContent.startsWith("Ticket for Ada"), null, { timeout: 5000 });
  const ticket = await tab.textContent("#status");
  expect("mutations use POST", attempts.map(([method]) => method), ["POST", "POST", "POST"]);
  expect("retry reuses the key and payload", attempts.every(([, body]) => body === attempts[0][1]) && attempts[2][1].includes(ticket.split(" / ")[1]), true);
  expect("no retry after success", await tab.locator("#retry").count(), 0);
  expect("no page errors or warnings", problems, []);
} finally {
  await browser.close();
  server.kill();
}
report();
