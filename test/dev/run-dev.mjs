// The start-mode example under `vite dev`, while its PureScript is edited: a
// changed server module and a new lazy component.
import { readFileSync, rmSync, writeFileSync } from "node:fs";
import { join } from "node:path";
import { createServer } from "vite";
import { checks, freePort, launch, open, rootDir, run } from "../support.mjs";

const { catches, report } = checks("dev-mode");
const example = join(rootDir, "examples", "src", "StartMode");

// Solid's server-side diagnostics, e.g. a lazy component it can't preload.
const diagnostics = [];
for (const level of ["log", "warn", "error"]) {
  const original = console[level];
  console[level] = (...args) => {
    const text = args.map(String).join(" ");
    if (/^\[[A-Z_]+\]/.test(text)) diagnostics.push(text.split("\n")[0]);
    original(...args);
  };
}

const port = await freePort();
const origin = `http://localhost:${port}`;
const server = await createServer({
  configFile: join(example, "Host", "vite.config.mjs"),
  server: { port, strictPort: true },
  logLevel: "warn",
});
await server.listen();

const edits = {
  [join(example, "Api.purs")]: (code) => code.replace('"hello "', '"hi "'),
  [join(example, "App.purs")]: (code) =>
    code
      .replace("import Examples.StartMode.Footer as Footer", "import Examples.StartMode.Badge as Badge\n$&")
      .replace("    , C.loading", '    , C.loading (H.p {} "") $ lazy Badge.badge { label: "added while running" }\n$&'),
};
const originals = Object.fromEntries(Object.keys(edits).map((file) => [file, readFileSync(file, "utf8")]));
const badge = join(example, "Badge.purs");

const browser = await launch();
try {
  const { tab, problems } = await open(browser, { timeout: 20000 });
  await tab.goto(origin, { waitUntil: "networkidle" });
  await tab.click("#ask");
  await tab.waitForFunction(() => document.querySelector("#answer").textContent !== "not asked");
  catches("a server function doesn't work under vite dev", await tab.textContent("#answer"), "hello button, from the server");

  for (const [file, edit] of Object.entries(edits)) writeFileSync(file, edit(originals[file]));
  writeFileSync(badge, readFileSync(join(example, "Footer.purs"), "utf8").replaceAll("Footer", "Badge").replaceAll("footer", "badge").replace("H.badge", "H.footer"));
  run("spago", ["build", "-q", "-p", "purs-solid-examples"]);

  await tab.waitForSelector("#badge");
  await tab.waitForLoadState("networkidle");
  catches("the open page doesn't pick up a new lazy component", await tab.textContent("#badge"), "added while running");
  const html = await (await fetch(origin)).text();
  catches("the server keeps running the old modules", ["hi page, from the server", "added while running"].filter((text) => !html.includes(text)), []);
  catches("the page logs an error or warning", problems, []);
  catches("Solid reports a problem on the server", diagnostics, []);
} finally {
  for (const [file, code] of Object.entries(originals)) writeFileSync(file, code);
  rmSync(badge, { force: true });
  rmSync(join(rootDir, "output", "Examples.StartMode.Badge"), { recursive: true, force: true });
  run("spago", ["build", "-q", "-p", "purs-solid-examples"]);
  await browser.close();
  await server.close();
}
report();
