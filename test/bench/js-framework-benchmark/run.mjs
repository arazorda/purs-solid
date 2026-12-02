// Runs krausest/js-framework-benchmark for purs-solid (built from this checkout)
// alongside the frameworks Effect UI's benchmark compares against.
//
//   node test/bench/js-framework-benchmark/run.mjs <dir> [harness args...]
//
// <dir> is where the harness is cloned, outside this repository. EFFECT_UI=<path>
// adds Effect UI, built from a built checkout of Effect-TS/ui. FRAMEWORKS=a,b
// runs only those entries. The browser is
// $CHROMIUM, else Playwright's Chromium. REVERSE=1 runs the frameworks in reverse
// order. Extra arguments go to the harness's `npm run bench`, e.g.
// `--count 3 --benchmark 01_ 07_`. Results are written to <dir>/webdriver-ts/results.

import { execFileSync, spawn } from "node:child_process";
import { appendFileSync, cpSync, existsSync, mkdirSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { loadavg } from "node:os";
import { join, resolve } from "node:path";
import { argv, env } from "node:process";
import { chromium as playwright } from "playwright";
import { rootDir } from "../../support.mjs";

const HARNESS_REV = "0f4e78932bf85ed60b163b801bbdbd720fdda54f";
const SOLID_2 = { "solid-js": "2.0.4", "@solidjs/web": "2.0.4", "@solidjs/babel-plugin": "2.0.3" };

const [target, ...harnessArgs] = argv.slice(2);
if (!target) throw new Error("usage: run.mjs <dir> [harness args...]");
const dir = resolve(target);
const here = join(rootDir, "test", "bench", "js-framework-benchmark");
const effectUi = env.EFFECT_UI && resolve(env.EFFECT_UI);
const chromium = env.CHROMIUM ?? playwright.executablePath();
const frameworks = env.FRAMEWORKS?.split(",") ?? ["vanillajs", "purs-solid", "solid-next", ...(effectUi ? ["effect-ui"] : []), "react-hooks", "vue", "svelte", "solid"];

const sh = (cmd, args, cwd) => execFileSync(cmd, args, { cwd, stdio: "inherit" });
const gitHead = (cwd) => execFileSync("git", ["rev-parse", "--short=7", "HEAD"], { cwd, encoding: "utf8" }).trim();
const entry = (name) => join(dir, "frameworks", "keyed", name);
const setVersion = (name, version) => {
  const file = join(entry(name), "package.json");
  const pkg = JSON.parse(readFileSync(file, "utf8"));
  pkg["js-framework-benchmark"].frameworkVersion = version;
  writeFileSync(file, `${JSON.stringify(pkg, null, 2)}\n`);
};

if (!existsSync(join(dir, ".git"))) sh("git", ["clone", "--filter=blob:none", "--sparse", "https://github.com/krausest/js-framework-benchmark.git", dir]);
sh("git", ["checkout", "--quiet", HARNESS_REV], dir);
const upstream = frameworks.filter((f) => f !== "purs-solid" && f !== "effect-ui");
sh("git", ["sparse-checkout", "set", "--no-cone", "/*", "!/frameworks/", ...upstream.map((f) => `/frameworks/keyed/${f}/`)], dir);
sh("git", ["checkout", "--", "frameworks"], dir);

sh("npm", ["ci", "--legacy-peer-deps"], dir);
sh("npm", ["ci"], join(dir, "server"));
sh("npm", ["ci"], join(dir, "webdriver-ts"));
sh("npm", ["run", "compile"], join(dir, "webdriver-ts"));

// purs-solid: the rows example with views compiled by the Vite plugin.
sh("npx", ["spago", "build"], rootDir);
sh("npx", ["purs-backend-es", "build"], rootDir);
sh("npx", ["vite", "build", "--config", join(rootDir, "test", "bench", "compiled", "vite.config.mjs")], rootDir);
rmSync(entry("purs-solid"), { recursive: true, force: true });
cpSync(join(here, "purs-solid"), entry("purs-solid"), { recursive: true });
mkdirSync(join(entry("purs-solid"), "dist"));
cpSync(join(rootDir, "dist", "bench-compiled", "bench.js"), join(entry("purs-solid"), "dist", "main.js"));
const { version } = JSON.parse(readFileSync(join(rootDir, "package.json"), "utf8"));
setVersion("purs-solid", `${version}-${gitHead(rootDir)}`);

// Solid 2: the harness's entry, moved to the Solid release purs-solid binds.
sh("npm", ["install", "--save-exact", ...Object.entries(SOLID_2).map(([name, v]) => `${name}@${v}`)], entry("solid-next"));

// Effect UI: its own harness entry with a tarball of packages/ui, as its run.sh builds it.
if (effectUi) {
  rmSync(entry("effect-ui"), { recursive: true, force: true });
  cpSync(join(effectUi, "packages", "ui", "benchmark", "js-framework-benchmark", "effect-ui"), entry("effect-ui"), { recursive: true });
  sh("pnpm", ["pack", "--pack-destination", entry("effect-ui")], join(effectUi, "packages", "ui"));
  setVersion("effect-ui", `0.0.0-${gitHead(effectUi)}`);
}

for (const f of frameworks.filter((f) => f !== "purs-solid")) {
  sh("npm", [f === "effect-ui" || f === "solid-next" ? "install" : "ci"], entry(f));
  sh("npm", ["run", "build-prod"], entry(f));
}

const server = spawn("npm", ["start"], { cwd: join(dir, "server"), detached: true, stdio: "ignore" });
server.unref();
const stop = () => {
  try {
    process.kill(-server.pid);
  } catch {}
};
process.on("exit", stop);
process.on("SIGINT", () => process.exit(130));
while (!(await fetch("http://localhost:8080/ls").then((r) => r.ok, () => false))) await new Promise((r) => setTimeout(r, 1000));

const webdriver = join(dir, "webdriver-ts");
const browser = ["--headless", "--chromeBinary", chromium];
sh("npm", ["run", "isKeyed", "--", ...browser, ...frameworks.map((f) => `keyed/${f}`)], webdriver);
const results = join(webdriver, "results");
rmSync(results, { recursive: true, force: true });
mkdirSync(results);
const load = (label) => appendFileSync(join(results, "load.txt"), `${label} ${new Date().toISOString()} ${loadavg().map((x) => x.toFixed(2)).join(" ")}\n`);
// One framework at a time: given several, the harness sorts them by name.
for (const f of env.REVERSE === "1" ? [...frameworks].reverse() : frameworks) {
  load(`${f} start`);
  sh("npm", ["run", "bench", "--", ...browser, ...harnessArgs, "--framework", `keyed/${f}`], webdriver);
}
load("end");
sh("node", [join(here, "summarize.mjs"), results], rootDir);
