import { existsSync, mkdirSync, readdirSync, readFileSync, writeFileSync } from "node:fs";
import path from "node:path";
import solid from "@solidjs/vite-plugin";
import { parseAst } from "vite";
import { pursViews } from "./compile.mjs";

const marker = "useServer";
const moduleName = /^[A-Z][\w']*(\.[A-Z][\w']*)*$/;
const compiledModule = /[\\/]output(-es)?[\\/]([^\\/]+)[\\/]index\.js$/;
const compiledOutput = /[\\/]output(-es)?[\\/][^\\/]+[\\/][^\\/]+\.js$/;
const entries = { app: "app", middleware: "middleware" };

// The spago workspace's output directory: `output-es` when the workspace's
// backend command is purs-backend-es.
const findOutput = (from) => {
  for (let dir = path.resolve(from); ; dir = path.dirname(dir)) {
    const file = path.join(dir, "spago.yaml");
    const config = existsSync(file) ? readFileSync(file, "utf8") : "";
    if (/^workspace:/m.test(config)) return path.join(dir, /^\s+cmd:.*purs-backend-es/m.test(config) ? "output-es" : "output");
    if (dir === path.dirname(dir)) throw new Error(`purs-solid/vite: no spago workspace above ${from}`);
  }
};

// Solid's start options take files inside the Vite root with a default export,
// so each PureScript entry gets a one-line module under node_modules.
const entryFile = (root, output, option, module) => {
  const compiled = path.join(output, module, "index.js");
  if (!existsSync(compiled)) throw new Error(`purs-solid/vite: start.${option} is ${module}, but ${compiled} does not exist`);
  const file = path.join(root, "node_modules", ".purs-solid", `${option}.js`);
  mkdirSync(path.dirname(file), { recursive: true });
  writeFileSync(file, `export { ${entries[option]} as default } from ${JSON.stringify(compiled)};\n`);
  return file;
};

// `lazy`, `clientOnly` and `layoutLazy` name their module in a
// `"purs-solid:lazy:<name>"` literal at the call site. Each call site registers
// a static import of the module, so it becomes its own chunk.
const lazyName = /"purs-solid:lazy:([^"]+)"/g;

const registerLazyModules = (code, id) => {
  const output = path.dirname(path.dirname(id));
  const modules = new Set(
    [...code.matchAll(lazyName)].map(([, name]) => (/\.[a-z_][\w']*$/.test(name) ? name.slice(0, name.lastIndexOf(".")) : name))
  );
  const registrations = [...modules].map((module) => {
    if (!existsSync(path.join(output, module, "index.js"))) throw new Error(`purs-solid/vite: ${id} loads ${module} lazily, but it isn't compiled`);
    return `$$registerLazyModule(${JSON.stringify(module)}, () => import(${JSON.stringify(`../${module}/index.js`)}));`;
  });
  return `import { registerLazyModule as $$registerLazyModule } from "../Solid.Internal.View/foreign.js";\n${registrations.join("\n")}\n${code}`;
};

const exportName = (node) => node.name ?? node.value;

// The public value exports of a compiled module, as export specifiers, when it
// re-exports `useServer`. purs output states both in its exports. purs-backend-es
// exports every top-level binding and drops re-exports, so they come from the
// module's CoreFn, with names escaped the way the backend escapes them.
const serverExports = (id, module, specifiers) => {
  if (!/[\\/]output-es[\\/]/.test(id)) {
    if (!specifiers.some((s) => s.reExport && exportName(s.exported) === marker)) return null;
    return specifiers.filter((s) => !s.reExport);
  }
  const corefn = path.join(path.dirname(path.dirname(path.dirname(id))), "output", module, "corefn.json");
  const { exports, reExports } = JSON.parse(readFileSync(corefn, "utf8"));
  if (!reExports["Solid.Start.UseServer"]?.includes(marker)) return null;
  return exports.map((name) => {
    const escaped = [name, `$$${name}`, name.replaceAll("'", "$p")];
    const found = specifiers.find((s) => !s.reExport && escaped.includes(exportName(s.exported)));
    if (!found) throw new Error(`purs-solid/vite: can't find the export ${module}.${name} in ${id}`);
    return found;
  });
};

// A server module becomes a `"use server"` module exporting only its public
// values. On the server each is checked to be a `serverFunction`, since the
// client only ever sees them as server references.
const markServerModule = (code, id, module, server) => {
  const statements = parseAst(code).body.filter((node) => node.type.startsWith("Export"));
  const specifiers = statements.flatMap((node) => (node.specifiers ?? []).map((s) => ({ ...s, reExport: !!node.source })));
  const exports = serverExports(id, module, specifiers);
  if (!exports) return null;
  let result = code;
  for (const node of statements.toReversed()) result = result.slice(0, node.start) + result.slice(node.end);
  result += `\nexport { ${exports.map((s) => code.slice(s.start, s.end)).join(", ")} };\n`;
  if (server) {
    const values = exports.map((s) => `${JSON.stringify(exportName(s.exported))}: ${s.local.name}`);
    result +=
      `for (const [name, value] of Object.entries({ ${values.join(", ")} })) {\n` +
      `  if (!value?.[Symbol.for("purs-solid/server-function")]) throw new Error(\`purs-solid: ${module}.\${name} is exported from a server module, so it must be a serverFunction\`);\n` +
      `}\n`;
  }
  return `"use server";\n${result}`;
};

// `@solidjs/vite-plugin` with PureScript defaults: server modules compiled
// from the spago output, server functions on in start mode, and `start.app`
// / `start.middleware` given as module names (`app` defaults to module `App`).
// Views compile to Solid templates (`./compile.mjs`) unless `compileViews: false`.
export default function pursSolid({ compileViews = true, ...options } = {}) {
  const start = options.start === true ? {} : options.start;
  const serverFunctions = options.serverFunctions ?? (start ? true : undefined);
  const include = serverFunctions?.filter?.include ?? "src/**/*.{jsx,tsx,tsrx,ts,js,mjs,cjs}";
  const solidOptions = {
    ...options,
    ...(start ? { start: { ...start } } : {}),
    ...(serverFunctions
      ? {
          serverFunctions: {
            ...(serverFunctions === true ? {} : serverFunctions),
            filter: { ...serverFunctions.filter, include: [include, compiledModule].flat() },
          },
        }
      : {}),
  };

  const plugin = {
    name: "purs-solid",
    enforce: "pre",
    config(config) {
      if (!start) return;
      const root = path.resolve(config.root ?? process.cwd());
      const output = findOutput(root);
      const app = start.app ?? (existsSync(path.join(output, "App", "index.js")) ? "App" : undefined);
      for (const [option, module] of Object.entries({ app, middleware: start.middleware })) {
        if (module && moduleName.test(module)) solidOptions.start[option] = entryFile(root, output, option, module);
      }
    },
    transform: {
      filter: { id: compiledModule, code: /useServer|Solid\$dStart\$dServerFunction/ },
      handler(code, id) {
        const [, , module] = id.match(compiledModule);
        const result = markServerModule(code, id, module, this.environment.config.consumer === "server");
        return result && { code: result, map: null };
      },
    },
  };
  const lazy = {
    name: "purs-solid:lazy",
    enforce: "pre",
    transform: {
      filter: { id: compiledModule, code: /"purs-solid:lazy:/ },
      handler(code, id) {
        return { code: registerLazyModules(code, id), map: null };
      },
    },
  };
  // Bundled, only registered modules load.
  const noFallback = {
    name: "purs-solid:lazy-fallback",
    enforce: "pre",
    transform: {
      filter: { id: /[\\/]Solid\.Internal\.View[\\/]foreign\.js$/ },
      handler(code) {
        return {
          code: code.replace("import(/* @vite-ignore */ specifier)", "Promise.reject(new Error(`purs-solid: ${name} is loaded lazily, but no module names it`))"),
          map: null,
        };
      },
    },
  };
  // Server-side `lazy` finds a module's client assets, to load them before
  // hydration, through a `$$moduleUrl` export. Solid's JSX transform adds it to
  // JSX modules; compiled PureScript gets it here (not server modules, whose
  // every export is a server function).
  let root = process.cwd();
  const moduleUrl = {
    name: "purs-solid:module-url",
    enforce: "pre",
    configResolved(config) {
      root = config.root;
    },
    transform: {
      filter: { id: compiledModule },
      handler(code, id) {
        if (this.environment.config.consumer !== "server" || code.startsWith('"use server"')) return null;
        const url = path.relative(root, id).split(path.sep).join("/");
        return { code: `${code}\nexport const $$moduleUrl = ${JSON.stringify(url)};\n`, map: null };
      },
    },
  };
  // `purs` rewrites a burst of output files per build, and compiled modules
  // have no HMR boundary. Vite's per-file handling would reload the browser
  // and hot-update the server mid-burst, so a page renders on half-updated
  // modules or hydrates against a server render of the other version. Once
  // the burst settles, the server's modules are reloaded, then the browser.
  let devServer;
  let settle;
  const reload = {
    name: "purs-solid:reload",
    apply: "serve",
    configureServer(server) {
      devServer = server;
    },
    hotUpdate({ file }) {
      if (!compiledOutput.test(file)) return;
      clearTimeout(settle);
      settle = setTimeout(() => {
        const { client, ...others } = devServer.environments;
        for (const environment of Object.values(others)) environment.hot.send({ type: "full-reload" });
        client.hot.send({ type: "full-reload" });
      }, 100);
      return [];
    },
  };
  const views = compileViews ? [pursViews({ hydratable: !!options.ssr })] : [];
  return [...views, plugin, lazy, noFallback, moduleUrl, reload, solid(solidOptions)];
}
