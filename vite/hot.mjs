// Makes a compiled module's components replaceable under `vite dev`.
//
// Components and plain views are given to `hot-runtime.js`, as is every other
// binding, so that running the module again keeps the values that an edit
// didn't change. Other modules still hold those: a new `Home` constructor would
// not match a `Home` that was created before.
import { createHash } from "node:crypto";
import { fileURLToPath } from "node:url";
import { parseAst } from "vite";
import { findViews } from "./views.mjs";

const runtime = fileURLToPath(new URL("./hot-runtime.js", import.meta.url));

// `added` are the modules that the code uses without a name: the ones it
// exports from, and the ones that `lazy` loads. They get a static import.
const read = (code) => {
  const added = new Map([...code.matchAll(/(?:^\} from |\bimport\()"(.+?)"/gm)].map(([, source], i) => [source, `$import${i}`]));
  const imports = new Map([...added].map(([source, name]) => [name, source]));
  const bindings = new Map();
  const reexports = [];
  const exported = new Set();
  const program = parseAst(code);
  for (const node of program.body) {
    if (node.type === "ImportDeclaration") for (const { local } of node.specifiers) imports.set(local.name, node.source.value);
    if (node.type === "VariableDeclaration") for (const { id, init } of node.declarations) if (init) bindings.set(id.name, init);
    if (node.type !== "ExportNamedDeclaration") continue;
    if (node.source) reexports.push(added.get(node.source.value));
    else for (const { local } of node.specifiers) exported.add(local.name);
  }
  return { program, imports, added, bindings, reexports, exported };
};

const componentKind = ({ type, callee }, imports) =>
  type === "CallExpression" && imports.get(callee.object?.name) === "../Solid.Component/index.js" && /^(component|setup)$/.test(callee.property.name) ? callee.property.name : null;

// Splits a node's source at the names of the module's bindings and imports.
const tokens = (code, node, isName, added) => {
  const result = [];
  let position = node.start;
  const visit = (value) => {
    if (Array.isArray(value)) return value.forEach(visit);
    if (typeof value?.type !== "string") return;
    if (value.type === "ImportExpression") {
      result.push(code.slice(position, value.start), { name: added.get(value.source.value) });
      position = value.start;
    } else if (value.type === "Identifier" && isName(value.name)) {
      result.push(code.slice(position, value.start), { name: value.name });
      position = value.end;
    } else if (value.type === "MemberExpression" && !value.computed) visit(value.object);
    else if (value.type === "Property" && !value.computed) visit(value.value);
    else Object.values(value).forEach(visit);
  };
  visit(node);
  return [...result, code.slice(position, node.end)];
};

// What each binding of a module depends on. The signature covers the source of
// the binding and of the local ones it uses, up to the next component. They're
// numbered, because `purs` renames `pure1` to `pure2` when another is added.
export const readBindings = (code) => {
  const { program, imports, added, bindings, reexports, exported } = read(code);
  const views = findViews(program);
  const kinds = new Map([...bindings].map(([name, init]) => [name, componentKind(init, imports) ?? views.get(name)]));
  if (![...kinds.values()].some(Boolean)) return null;
  const sources = new Map([...bindings].map(([name, init]) => [name, tokens(code, init, (id) => bindings.has(id) || imports.has(id), added)]));
  const describe = (name) => {
    const hash = createHash("sha256");
    const used = new Set();
    const local = [name];
    for (const binding of local) {
      for (const token of sources.get(binding)) {
        if (typeof token === "string") hash.update(token);
        else if (imports.has(token.name)) used.add(token.name) && hash.update(`import ${token.name}`);
        else if (kinds.get(token.name)) hash.update(`component ${token.name}`);
        else {
          if (!local.includes(token.name)) local.push(token.name);
          hash.update(`local ${local.indexOf(token.name)}`);
        }
      }
      hash.update("\0");
    }
    return { kind: kinds.get(name) ?? "value", exported: exported.has(name), signature: hash.digest("base64url").slice(0, 16), imports: [...used] };
  };
  return { bindings: new Map([...bindings.keys()].map((name) => [name, describe(name)])), added, reexports };
};

// `code` is the module after `views.mjs`, which adds bindings and keeps the rest.
export const makeHot = (code, { bindings, added, reexports }) => {
  let result = "";
  let position = 0;
  for (const [name, init] of read(code).bindings) {
    if (!bindings.has(name)) continue;
    const { kind, exported, signature, imports } = bindings.get(name);
    result += `${code.slice(position, init.start)}$hot.${kind}(${JSON.stringify(name)}, "${signature}", [${imports.join(", ")}], () => (${code.slice(init.start, init.end)}), ${exported})`;
    position = init.end;
  }
  const imports = [...added].map(([source, name]) => `import * as ${name} from ${JSON.stringify(source)};\n`);
  return `import { hotModule as $hotModule } from ${JSON.stringify(runtime)};
${imports.join("")}const $hot = $hotModule(import.meta.hot);
${reexports.map((name) => `$hot.value("${name}", "", [${name}], () => null, true);\n`).join("")}${result}${code.slice(position)}
if (import.meta.hot) import.meta.hot.accept($hot.accept());
`;
};
