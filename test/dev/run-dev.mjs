// The start-mode example under `vite dev`, while its PureScript is edited. The
// plugin compiles it.
import { readFileSync, rmSync, writeFileSync } from "node:fs";
import { delimiter, join } from "node:path";
import { env } from "node:process";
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

env.PATH = [join(rootDir, "node_modules", ".bin"), env.PATH].join(delimiter);
const port = await freePort();
const origin = `http://localhost:${port}`;
const server = await createServer({
  configFile: join(example, "Host", "vite.config.mjs"),
  server: { port, strictPort: true },
  logLevel: "warn",
});
await server.listen();

const api = join(example, "Api.purs");
const app = join(example, "App.purs");
const footer = join(example, "Footer.purs");
const badge = join(example, "Badge.purs");
const originals = new Map([api, app, footer].map((file) => [file, readFileSync(file, "utf8")]));
const edit = (file, ...replacements) => {
  const before = readFileSync(file, "utf8");
  const after = replacements.reduce((code, [from, to]) => code.replace(from, to), before);
  if (after === before) throw new Error(`Nothing to edit in ${file}`);
  writeFileSync(file, after);
};

const browser = await launch();
try {
  const { tab, problems } = await open(browser, { timeout: 20000 });
  const textOf = (selector) => tab.textContent(selector);
  const shows = (selector, text) => tab.waitForFunction(([selector, text]) => document.querySelector(selector)?.textContent === text, [selector, text]);
  const overlay = () => tab.evaluate(() => document.querySelector("vite-error-overlay")?.shadowRoot.querySelector(".message-body").textContent ?? "");
  await tab.goto(origin, { waitUntil: "networkidle" });
  await tab.click("#ask");
  await tab.waitForFunction(() => document.querySelector("#answer").textContent !== "not asked");
  catches("a server function doesn't work under vite dev", await textOf("#answer"), "hello button, from the server");

  await tab.fill("[name=name]", "typed");
  edit(footer, ['"footer" } label', '"footer" } 1']);
  await tab.waitForSelector("vite-error-overlay");
  catches("a type error isn't shown in the browser", (await overlay()).includes("StartMode/Footer.purs:9:"), true);
  edit(footer, ['"footer" } 1', '"footer" } label']);
  await tab.waitForFunction(() => !document.querySelector("vite-error-overlay") && document.querySelector("#footer"));
  catches("fixing a type error resets the page", await tab.inputValue("[name=name]"), "typed");
  edit(footer, ['"footer" } label', '"footer" } [ H.b {} label ]']);
  await tab.waitForSelector("#footer b");
  catches("an edited view resets the rest of the page", [await tab.inputValue("[name=name]"), await textOf("#answer")], ["typed", "hello button, from the server"]);

  writeFileSync(
    badge,
    `module Examples.StartMode.Badge (Mode(..), badge, start) where

import Prelude

import Solid.DOM.HTML as H
import Solid.JSX (JSX)

data Mode = Loud | Quiet

start :: String
start = "added"

badge :: { label :: String, mode :: Mode } -> JSX
badge { label, mode } = H.p { id: "badge" } case mode of
  Loud -> label <> "!"
  Quiet -> label
`,
  );
  edit(app, ["import Examples.StartMode.Footer as Footer", "import Examples.StartMode.Badge as Badge\n$&"], [
    "    , C.loading",
    '    , C.loading (H.p {} "") $ lazy Badge.badge { label: Badge.start, mode: Badge.Loud }\n    , C.loading (H.p {} "") $ lazy Badge.badge { label: "", mode: Badge.Quiet }\n$&',
  ]);
  edit(api, ['"hello "', '"hi "']);
  await shows("#badge", "added!");
  await tab.waitForLoadState("networkidle");
  const html = await (await fetch(origin)).text();
  catches("the server keeps running the old modules", ["hi page, from the server", "added!"].filter((text) => !html.includes(text)), []);

  await tab.fill("[name=name]", "typed");
  edit(badge, ['label <> "!"', 'label <> "?"']);
  await shows("#badge", "added?");
  catches("a value created before an edit doesn't match its constructor afterwards", [problems, await tab.inputValue("[name=name]")], [[], "typed"]);
  edit(badge, ['"added"', '"changed"']);
  await shows("#badge", "changed?");
  catches("the page logs an error or warning", problems, []);
  catches("Solid reports a problem on the server", diagnostics, []);
} finally {
  await browser.close();
  await server.close();
  for (const [file, code] of originals) writeFileSync(file, code);
  rmSync(badge, { force: true });
  rmSync(join(rootDir, "output", "Examples.StartMode.Badge"), { recursive: true, force: true });
  run("spago", ["build", "-q", "-p", "purs-solid-examples"]);
}
report();
