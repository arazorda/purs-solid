// The start-mode example, built for production.
import { spawn } from "node:child_process";
import { readdir, readFile } from "node:fs/promises";
import { join } from "node:path";
import { env } from "node:process";
import { checks, freePort, launch, open, rootDir, run } from "../support.mjs";

const { catches, report } = checks("start-mode");
const host = join(rootDir, "examples", "src", "StartMode", "Host");
const dist = join(host, "dist");
run("vite", ["build", "--config", join(host, "vite.config.mjs"), "--logLevel", "warn"]);

const assets = join(dist, "client", "assets");
const clientFiles = (await readdir(assets)).filter((file) => file.endsWith(".js"));
const clientCode = (await Promise.all(clientFiles.map((file) => readFile(join(assets, file), "utf8")))).join("\n");
catches("server code is in the client bundle", ["nowhere", "x-middleware"].filter((text) => clientCode.includes(text)), []);
catches("a lazy component isn't a chunk of its own", clientFiles.some((file) => file.startsWith("Examples.StartMode.Footer-")), true);

const port = await freePort();
const server = spawn("node", [join(dist, "server", "node.js")], { env: { ...env, PORT: String(port) }, stdio: ["ignore", "ignore", "inherit"] });
const origin = `http://127.0.0.1:${port}`;
for (let i = 0; i < 50 && !(await fetch(origin).catch(() => null)); i += 1) await new Promise((resolve) => setTimeout(resolve, 100));

const browser = await launch();
try {
  const page = await fetch(origin);
  const html = await page.text();
  catches("the middleware doesn't run", page.headers.get("x-middleware"), "purs-solid");
  catches("the server renders a page without its query, a request local or its lazy component", ["hello page, from the server", "loaded lazily"].filter((text) => !html.includes(text)), []);
  catches("the page doesn't preload the lazy chunk, so hydration waits for it", /Examples\.StartMode\.Footer-[\w-]+\.js/.test(html), true);

  const plain = await open(browser, { javaScriptEnabled: false });
  await plain.tab.goto(origin);
  await plain.tab.fill("[name=name]", "Ada");
  await plain.tab.click("#sign-up");
  catches("a form doesn't work without JavaScript", await plain.tab.textContent("#welcome"), "welcome Ada");

  const { tab, problems } = await open(browser);
  const calls = [];
  let mutation;
  tab.on("request", (request) => {
    if (!request.url().includes("/_server")) return;
    calls.push(request.method());
    if (request.method() === "POST") mutation = request.url();
  });
  await tab.goto(origin, { waitUntil: "networkidle" });
  catches("hydration calls the server for data that came with the page", calls, []);
  await tab.click("#ask");
  await tab.waitForFunction(() => document.querySelector("#answer").textContent !== "not asked");
  catches("a server function's answer is lost", await tab.textContent("#answer"), "hello button, from the server");
  await tab.click("#sign-up");
  await tab.waitForFunction(() => document.querySelector("#problem").textContent !== "");
  catches("a form action's result is lost", await tab.textContent("#problem"), "a name is required");
  await tab.fill("[name=name]", "Ada & Bob");
  await tab.click("#sign-up");
  catches("a form action's redirect is ignored, or its param isn't decoded", await tab.textContent("#welcome"), "welcome Ada & Bob");
  catches("the page logs an error or warning", problems, []);
  const asLink = await fetch(`${mutation}${mutation.includes("?") ? "&" : "?"}args=[]`, { redirect: "manual" });
  catches("a link on another site runs a mutation", asLink.status, 403);
} finally {
  await browser.close();
  server.kill();
}
report();
