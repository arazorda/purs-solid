// What purs-solid/vite does to compiled modules, for both backends. The
// start-mode suites cover a whole build.
import { mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join } from "node:path";
import pursSolid from "purs-solid/vite";
import { readBindings } from "../../vite/hot.mjs";
import { checks } from "../support.mjs";

const { catches, report } = checks("vite-plugin");

const root = mkdtempSync(join(tmpdir(), "purs-solid-vite-"));
const write = (path, text) => {
  mkdirSync(dirname(join(root, path)), { recursive: true });
  writeFileSync(join(root, path), text);
};
const plugin = (name, options = { start: true }) => pursSolid(options).find((p) => p.name === name);

const entry = (workspace, options) => {
  try {
    plugin("purs-solid", options).config({ root: join(root, workspace) });
    return readFileSync(join(root, workspace, "node_modules", ".purs-solid", "app.js"), "utf8");
  } catch (error) {
    return error.message;
  }
};
write("purs/spago.yaml", "package:\n  name: not-purs-backend-es\nworkspace:\n  packageSet:\n    registry: 1.0.0\n");
write("purs/output/App/index.js", "");
write("purs/output/App.Doc/index.js", "");
write("purs/output/App.Setup/index.js", "");
write("purs/output/App.RenderSetup/index.js", "");
write("purs/output/App.Css/foreign.js", 'import "./app.css";\nexport const x = 1;\n');
write("purs/output/App.Css/index.js", 'import { x } from "./foreign.js";\nexport { x };\n');
write("purs/output/App.Other/foreign.js", "export const x = 1;\n");
write("purs/output/App.Other/index.js", 'import { x } from "./foreign.js";\nexport { x };\n');
write("es/spago.yaml", "workspace:\n  backend:\n    cmd: purs-backend-es\n");
write("es/output-es/App/index.js", "");
catches("the app is looked up in the wrong output folder", ["purs", "es"].map((dir) => /output[^/]*\/App/.exec(entry(dir, { start: true }))?.[0]), ["output/App", "output-es/App"]);
catches("an app that isn't compiled fails deep inside Vite", entry("purs", { start: { app: "Missing.App" } }).startsWith("purs-solid/vite: start.app is Missing.App, but"), true);
plugin("purs-solid", { start: { app: "App", document: "App.Doc", serverSetup: "App.Setup", clientSetup: "App.Setup", serverRenderSetup: "App.RenderSetup" } }).config({ root: join(root, "purs") });
catches(
  "start.document or setup entries aren't wrapped as shims",
  [
    readFileSync(join(root, "purs", "node_modules", ".purs-solid", "document.js"), "utf8").includes("document(() => props.children)()"),
    readFileSync(join(root, "purs", "node_modules", ".purs-solid", "serverSetup.js"), "utf8").includes("serverSetup();"),
    readFileSync(join(root, "purs", "node_modules", ".purs-solid", "clientSetup.js"), "utf8").includes("clientSetup();"),
    readFileSync(join(root, "purs", "node_modules", ".purs-solid", "serverRenderSetup.js"), "utf8").includes("export { serverRenderSetup as default }"),
  ],
  [true, true, true, true]
);

const shake = (id, code) => plugin("purs-solid:shake").transform.handler.call({ environment: { config: { consumer: "client" } } }, code, join(root, id));
catches("a CSS import in foreign.js is marked side-effect-free", shake("purs/output/App.Css/foreign.js", 'import "./app.css";\nexport const x = 1;\n'), null);
catches("index.js importing a side-effecting foreign.js is marked side-effect-free", shake("purs/output/App.Css/index.js", 'import { x } from "./foreign.js";\nexport { x };\n'), null);
catches("a normal foreign.js loses tree-shaking", shake("purs/output/App.Other/foreign.js", "export const x = 1;\n")?.moduleSideEffects, false);
catches("a normal index.js loses tree-shaking", shake("purs/output/App.Other/index.js", 'import { x } from "./foreign.js";\nexport { x };\n')?.moduleSideEffects, false);

const split = (code) => plugin("purs-solid:lazy").transform.handler(code)?.code;
const imports = 'import * as Solid$dComponent from "../Solid.Component/index.js";\nimport * as App$dPage from "../App.Page/index.js";\n';
const lazy = 'Solid$dComponent.lazy({ name: "view", load: () => import("../App.Page/index.js") })';
catches("a lazy component stays in the main bundle", split(`${imports}const page = Solid$dComponent.lazy(App$dPage.view);\n`), `import * as Solid$dComponent from "../Solid.Component/index.js";\nconst page = ${lazy};\n`);
catches("a module that is also used directly loses its import", split(`${imports}const page = Solid$dComponent.lazy(App$dPage.view);\nconst title = App$dPage.title;\n`), `${imports}const page = ${lazy};\nconst title = App$dPage.title;\n`);
catches("another module's lazy is rewritten", split('import * as Control_Lazy from "../Control.Lazy/index.js";\nimport * as A from "../A/index.js";\nvar x = Control_Lazy.lazy(A.b);\n'), undefined);

const mark = (id, code, consumer) => plugin("purs-solid").transform.handler.call({ environment: { config: { consumer } } }, code, join(root, id))?.code;
const pursModule = 'var greet = f();\nvar secret = 1;\nexport {\n    greet\n};\nexport {\n    useServer\n} from "../Solid.Start.UseServer/index.js";\n';
const esModule = "const greet$p = f();\nconst secret = 1;\nexport {greet$p, secret};\n";
write("es/output/App.Api/corefn.json", JSON.stringify({ exports: ["greet'"], reExports: { "Solid.Start.UseServer": ["useServer"] } }));
const exported = (code) => [code.startsWith('"use server";'), /export \{ (.*) \};/.exec(code)?.[1]];
catches("a server module ships to the browser", exported(mark("purs/output/App.Api/index.js", pursModule, "client")), [true, "greet"]);
catches("purs-backend-es output exposes a private binding as a server function", exported(mark("es/output-es/App.Api/index.js", esModule, "client")), [true, "greet$p"]);
catches("exporting something else than a server function goes unnoticed", mark("purs/output/App.Api/index.js", pursModule, "server").includes("must be a serverQuery or serverMutation"), true);
catches("an ordinary module becomes a server module", mark("purs/output/App.Other/index.js", "var x = 1;\nexport {\n    x\n};\n", "client"), undefined);

const hotModule = (pure, helper) => `import * as Solid_Component from "../Solid.Component/index.js";
import * as Lib from "../Lib/index.js";
var ${pure} = Lib.pure(Lib.applicative);
var even = function (n) { return ${helper} || odd(n - 1); };
var odd = function (n) { return even(n - 1); };
var app = /* #__PURE__ */ Solid_Component.setup(${pure}(odd));
export { app };`;
const signature = (...source) => readBindings(hotModule(...source)).bindings.get("app").signature;
catches("a component resets because purs renamed a helper", signature("pure", "n === 0") === signature("pure1", "n === 0"), true);
catches("an edit to a helper doesn't reach the component that uses it", signature("pure", "n === 0") === signature("pure", "n === 2"), false);

const sources = {
  "App.Strict": ["src/App/Strict.purs", 'module App.Strict where\nimport App.Html (bold)\nimport App.Db (find)\nimport Lib (x)\n-- untrack\n{- liftSetup -}\nquote = \'"\'\ntext = "unsafeCoerce"\nforeign import data Db :: Type\n'],
  "App.Html": ["src/App/Html.purs", "module App.Html where\nimport Solid.DOM as DOM\n\nbold = DOM.unsafeTrustedHtml\n"],
  "App.Db": ["src/App/Db.purs", "module App.Db where\nforeign import find :: Int\n"],
  Lib: [".spago/p/lib-1.0.0/src/Lib.purs", "module Lib where\nx = unsafeCoerce 1\n"],
};
for (const [file, source] of Object.values(sources)) write(`purs/${file}`, source);
write("purs/output/cache-db.json", JSON.stringify(Object.fromEntries(Object.entries(sources).map(([module, [file]]) => [module, { [file.replace(".purs", ".js")]: [], [file]: [] }]))));
const strict = (option) => {
  try {
    return plugin("purs-solid:strict", option).transform.handler.call({ environment: { name: "client" } }, "", join(root, "purs/output/App.Strict/index.js"));
  } catch (error) {
    return error.message.match(/^  .*/gm);
  }
};
catches("unsafe code in an imported module passes by default, or a comment, a string or a dependency is reported", strict(), ["  src/App/Html.purs:4 unsafeTrustedHtml", "  src/App/Db.purs:2 foreign import find"]);
catches("a reviewed module is still rejected", strict({ strict: { allow: ["App.Html", "App.Db"] } }), undefined);

const names = 'export const attributeName = (label) => label.toLowerCase();\nexport const eventName = (label) => label;\n';
write("purs/output/Solid.Internal.Names/index.js", names);
const compile = async (code) => {
  const handler = plugin("purs-solid:views", {}).transform.handler;
  const result = await handler.call({ environment: { config: { consumer: "client" } } }, code, join(root, "purs/output/App.View/index.js"));
  return result?.code ?? "";
};
const templates = (code) => [...code.matchAll(/template\(`(.*?)`/g)].map((match) => match[1]);
const pursView = (props, children) => `import * as Solid_DOM_HTML from "../Solid.DOM.HTML/index.js";\nvar p = Solid_DOM_HTML.p(d1);\nvar p1 = p(d2);\nvar b = Solid_DOM_HTML.b(d1)(d2);\nvar a = Solid_DOM_HTML.a(d1)(d2);\nvar view = function (x) { return p1(${props})(${children}); };\n`;
const esView = 'const p = (() => { const d = f(1); return dict => Solid$dInternal$dProps.elementImpl(false, "p", d, dict.toChildren); })();\nconst p1 = p(d2);\nconst b = (() => Solid$dInternal$dProps.elementImpl(false, "b", d1, d2))();\nconst view = x => p1({class: "c"})([b({})("t")]);\n';
catches("a view isn't compiled, so rows are slow to create", [templates(await compile(pursView('{ "class": "c" }', '[ b({})("t") ]'))), templates(await compile(esView))], [["<p class=c><b>t"], ["<p class=c><b>t"]]);
const converted = await compile(pursView('{ "aria-hidden": true }', '[ a({ href: "java\\nscript:x" })("t") ]'));
catches("a compiled view skips a prop's conversion", [templates(converted), converted.includes('a$parts.attributes({ "href": "java\\nscript:x" })')], [["<p aria-hidden=true><a>t"], true]);
catches("HTML that the browser would rearrange fails while hydrating", await compile(pursView("{}", '[ p1({})("t") ]')).catch((error) => /malformed/.test(error.message)), true);

rmSync(root, { recursive: true, force: true });
report();
