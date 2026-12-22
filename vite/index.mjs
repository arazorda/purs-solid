import { existsSync, mkdirSync, readdirSync, readFileSync, writeFileSync } from "node:fs";
import path from "node:path";
import solid from "@solidjs/vite-plugin";
import { parseAst } from "vite";
import { devServer } from "./dev.mjs";
import { makeHot, readBindings } from "./hot.mjs";
import { strictChecker } from "./strict.mjs";
import { compileViews } from "./views.mjs";

const marker = "useServer";
const moduleName = /^[A-Z][\w']*(\.[A-Z][\w']*)*$/;
const compiledModule = /[\\/]output(-es)?[\\/]([^\\/]+)[\\/]index\.js$/;
const compiledOutput = /[\\/]output(-es)?[\\/][^\\/]+[\\/][^\\/]+\.js$/;
const assetImport = /^\s*import\s+(?:[\s\S]*?\s+from\s+)?["'][^"']+\.(?:css|scss|sass|less|styl|pcss)(?:\?[^"']*)?["']/m;
const entryShims = {
  app: (compiled) => `export { app as default } from ${JSON.stringify(compiled)};\n`,
  middleware: (compiled) => `export { middleware as default } from ${JSON.stringify(compiled)};\n`,
  document: (compiled) =>
    `import { document } from ${JSON.stringify(compiled)};\nexport default (props) => document(() => props.children)();\n`,
  serverSetup: (compiled) => `import { serverSetup } from ${JSON.stringify(compiled)};\nserverSetup();\n`,
  clientSetup: (compiled) => `import { clientSetup } from ${JSON.stringify(compiled)};\nclientSetup();\n`,
  serverRenderSetup: (compiled) => `export { serverRenderSetup as default } from ${JSON.stringify(compiled)};\n`,
};

const findWorkspace = (from) => {
  for (let dir = path.resolve(from); ; dir = path.dirname(dir)) {
    const file = path.join(dir, "spago.yaml");
    const config = existsSync(file) ? readFileSync(file, "utf8") : "";
    if (/^workspace:/m.test(config)) return { dir, backend: /^\s+cmd:.*purs-backend-es/m.test(config) };
    if (dir === path.dirname(dir)) return null;
  }
};

// Solid's start options take files inside the Vite root with a default export,
// so each PureScript entry gets a one-line module under node_modules.
const entryFile = (root, output, option, module) => {
  const compiled = path.join(output, module, "index.js");
  if (!existsSync(compiled)) throw new Error(`purs-solid/vite: start.${option} is ${module}, but ${compiled} does not exist`);
  const file = path.join(root, "node_modules", ".purs-solid", `${option}.js`);
  mkdirSync(path.dirname(file), { recursive: true });
  writeFileSync(file, entryShims[option](compiled));
  return file;
};

// Turns `lazy(Page.view)` into a dynamic import of `Page`, and drops its static
// import unless something else in the module uses it.
const splitLazyImports = (code) => {
  const imports = new Map([...code.matchAll(/^import \* as (\S+) from "(.+)";?\n/gm)].map(([line, name, url]) => [name, { line, url }]));
  const split = new Set();
  let result = code.replace(/([\w$]+)\.(lazy|clientOnly)\(([\w$]+)\.([\w$]+)\)/g, (call, component, method, module, name) => {
    if (imports.get(component)?.url !== "../Solid.Component/index.js" || !imports.has(module)) return call;
    split.add(module);
    return `${component}.${method}({ name: ${JSON.stringify(name)}, load: () => import(${JSON.stringify(imports.get(module).url)}) })`;
  });
  for (const name of split) {
    const used = new RegExp(`(?<![\\w$.])${name.replaceAll("$", "\\$")}\\.`).test(result);
    if (!used) result = result.replace(imports.get(name).line, "");
  }
  return split.size > 0 ? { code: result, map: null } : null;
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
  if (!existsSync(corefn)) return null;
  const raw = readFileSync(corefn, "utf8");
  if (!raw.includes('"Solid.Start.UseServer"')) return null;
  const { exports, reExports } = JSON.parse(raw);
  if (!reExports?.["Solid.Start.UseServer"]?.includes(marker)) return null;
  return exports.map((name) => {
    const escaped = [name, `$$${name}`, name.replaceAll("'", "$p")];
    const found = specifiers.find((s) => !s.reExport && escaped.includes(exportName(s.exported)));
    if (!found) throw new Error(`purs-solid/vite: can't find the export ${module}.${name} in ${id}`);
    return found;
  });
};

// A server module becomes a `"use server"` module exporting only its public
// values. On the server each is checked to be a server function, since the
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
      `  if (!value?.[Symbol.for("purs-solid/server-function")]) throw new Error(\`purs-solid: ${module}.\${name} is exported from a server module, so it must be a serverQuery or serverMutation\`);\n` +
      `}\n`;
  }
  return `"use server";\n${result}`;
};

// `@solidjs/vite-plugin` with PureScript defaults: server modules compiled
// from the spago output, server functions on in start mode, and `start.app`
// / `start.middleware` given as module names (`app` defaults to module `App`).
// Fails the build if the app uses what the types can't check, except in the
// modules listed in `strict: { allow: ["My.Module"] }`. `strict: false` is off.
export default function pursSolid({ strict = true, ...options } = {}) {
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
    config(config, { command } = {}) {
      if (!start) return;
      const root = path.resolve(config.root ?? process.cwd());
      const workspace = findWorkspace(root);
      if (!workspace) throw new Error(`purs-solid/vite: no spago workspace above ${root}`);
      const output = path.join(workspace.dir, workspace.backend && command !== "serve" ? "output-es" : "output");
      const app = start.app ?? (existsSync(path.join(output, "App", "index.js")) ? "App" : undefined);
      const startEntries = {
        app,
        middleware: start.middleware,
        document: start.document,
        serverSetup: start.serverSetup,
        clientSetup: start.clientSetup,
        serverRenderSetup: start.serverRenderSetup,
      };
      for (const [option, module] of Object.entries(startEntries)) {
        if (module && moduleName.test(module)) solidOptions.start[option] = entryFile(root, output, option, module);
      }
    },
    transform: {
      filter: { id: compiledModule },
      handler(code, id) {
        const [, es, module] = id.match(compiledModule);
        if (!es && !code.includes(marker)) return null;
        const result = markServerModule(code, id, module, this.environment.config.consumer === "server");
        return result && { code: result, map: null };
      },
    },
  };
  const dev = devServer(findWorkspace, compiledOutput);
  const check = strictChecker(strict.allow);
  const strictMode = {
    name: "purs-solid:strict",
    enforce: "pre",
    transform: {
      filter: { id: compiledOutput },
      handler(code, id) {
        const [module, root] = [path.dirname(id), path.dirname(path.dirname(path.dirname(id)))];
        dev.load(this.environment.name, id, code, () => strict && compiledModule.test(id) && check(root, path.basename(module)));
      },
    },
  };
  const lazy = {
    name: "purs-solid:lazy",
    enforce: "pre",
    transform: {
      filter: { id: compiledModule, code: /\.(?:lazy|clientOnly)\(/ },
      handler: splitLazyImports,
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
  const views = {
    name: "purs-solid:views",
    enforce: "pre",
    transform: {
      filter: { id: compiledModule, code: /lementImpl|Solid\.(DOM\.HTML|DOM\.SVG|Component)/ },
      async handler(code, id) {
        if (code.startsWith('"use server"')) return null;
        const generate = this.environment.config.consumer === "server" ? "ssr" : "dom";
        const compiled = await compileViews(code, id, { generate, hydratable: !!(start || options.ssr) });
        const bindings = this.environment.mode === "dev" && this.environment.name === "client" && readBindings(code);
        if (bindings) return { code: makeHot(compiled ?? code, bindings), map: null };
        return compiled && { code: compiled, map: null };
      },
    },
  };
  // Importing a PureScript module does nothing, so the bundler can drop one that
  // nothing uses, such as `Effect.Aff`, whose FFI runs code to define itself.
  // Keep side effects on modules whose `foreign.js` imports stylesheets so CSS
  // isn't tree-shaken away. On the server, server modules register their functions.
  const hasAssetForeign = (id) => {
    const foreign = path.join(path.dirname(id), "foreign.js");
    return existsSync(foreign) && assetImport.test(readFileSync(foreign, "utf8"));
  };
  const shake = {
    name: "purs-solid:shake",
    transform: {
      filter: { id: compiledOutput },
      handler(code, id) {
        if (this.environment.config.consumer !== "client") return null;
        if (/[\\/]foreign\.js$/.test(id) && assetImport.test(code)) return null;
        if (compiledModule.test(id) && hasAssetForeign(id)) return null;
        return { code, map: null, moduleSideEffects: false };
      },
    },
  };
  // `vite dev` runs what `purs` writes, also if the build uses purs-backend-es.
  const devOutput = {
    name: "purs-solid:dev-output",
    apply: "serve",
    enforce: "pre",
    resolveId(source, importer) {
      return /[\\/]output-es[\\/]/.test(source) ? this.resolve(source.replace(/([\\/])output-es(?=[\\/])/, "$1output"), importer) : null;
    },
  };
  return [dev.plugin, strictMode, plugin, devOutput, lazy, moduleUrl, views, shake, solid(solidOptions)];
}
