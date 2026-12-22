import { execFileSync } from "node:child_process";
import { createServer } from "node:http";
import { readFile } from "node:fs/promises";
import { basename, delimiter, dirname, join } from "node:path";
import { cwd, env } from "node:process";
import { chromium } from "playwright";
import solid from "purs-solid/vite";
import { build } from "vite";

export const rootDir = cwd();

export const run = (command, args) =>
  execFileSync(command, args, {
    stdio: ["ignore", "ignore", "inherit"],
    env: { ...env, PATH: `${join(rootDir, "node_modules", ".bin")}${delimiter}${env.PATH}` },
  });

// Bundles an example, from `OUTPUT=output-es` for purs-backend-es. `compiled` is
// whether the Vite plugin compiles its views. Returns the modules in the bundle.
export const bundle = async (module, outfile, { compiled = true, ssr = false, hydratable = ssr } = {}) => {
  const input = join(rootDir, env.OUTPUT ?? "output", module, "index.js");
  const entry = { name: "entry", resolveId: (id) => (id === "entry" ? id : null), load: (id) => (id === "entry" ? `import { main } from ${JSON.stringify(input)}; main();` : null) };
  const { output } = await build({
    root: rootDir,
    configFile: false,
    logLevel: "warn",
    plugins: [entry, ...solid({ ssr: hydratable, strict: { allow: ["Test.Elements"] } }).filter((plugin) => compiled || plugin.name !== "purs-solid:views")],
    build: {
      outDir: dirname(outfile),
      emptyOutDir: false, // Suites build several bundles into one folder at once.
      ssr,
      rollupOptions: { input: ssr ? input : "entry", output: { format: ssr ? "es" : "iife", entryFileNames: basename(outfile) } },
    },
  });
  return Object.assign({}, ...output.map((chunk) => chunk.modules));
};

export const page = (script) =>
  `<!doctype html><html><head><meta charset="utf-8"></head><body><div id="main"></div><script src="${script}"></script></body></html>`;

// `routes` maps a URL path to a file path, or to a string served as HTML.
export const serve = (routes) =>
  new Promise((resolve) => {
    const server = createServer(async (request, response) => {
      const route = routes[request.url.split("?")[0]];
      if (route === undefined) return void response.writeHead(404).end();
      const mime = route.endsWith(".js") ? "text/javascript" : route.endsWith(".css") ? "text/css" : null;
      response.writeHead(200, { "content-type": `${mime ?? "text/html"}; charset=utf-8` });
      response.end(mime ? await readFile(route) : route);
    });
    server.listen(0, "127.0.0.1", () => resolve({ server, origin: `http://127.0.0.1:${server.address().port}` }));
  });

export const launch = () => chromium.launch();

// Opens a page and collects its errors and warnings.
export const open = async (browser, { timeout = 5000, ...options } = {}) => {
  const context = await browser.newContext(options);
  context.setDefaultTimeout(timeout);
  const tab = await context.newPage();
  const problems = [];
  tab.on("pageerror", (error) => problems.push(error.message));
  tab.on("console", (message) => {
    if (["error", "warning"].includes(message.type())) problems.push(message.text());
  });
  return { tab, problems };
};

// An unused port the OS picks. Its ephemeral range sits above the ports
// `fetch` and browsers refuse to connect to (e.g. 4045, 5060).
export const freePort = () =>
  new Promise((resolve, reject) => {
    const server = createServer();
    server.on("error", reject);
    server.listen(0, "127.0.0.1", () => {
      const { port } = server.address();
      server.close(() => resolve(port));
    });
  });

// Each check is named after the bug it catches.
export const checks = (name) => {
  let count = 0;
  const failures = [];
  return {
    catches(bug, actual, expected) {
      count += 1;
      if (JSON.stringify(actual) !== JSON.stringify(expected)) {
        failures.push(`${bug}: expected ${JSON.stringify(expected)}, got ${JSON.stringify(actual)}`);
      }
    },
    report() {
      if (failures.length > 0) {
        console.error(`[${name}] ${failures.length} of ${count} checks failed:\n${failures.map((f) => `  - ${f}`).join("\n")}`);
        process.exitCode = 1;
      } else {
        console.log(`[${name}] passed ${count} checks`);
      }
    },
  };
};
