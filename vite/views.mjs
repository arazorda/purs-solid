// Compiles the elements in compiled PureScript with Solid's JSX compiler.
//
// `H.td { class: "a", title } [ x ]` becomes `<td class="a" {...title}>{x}</td>`.
// Only what's literal in the source is read here. The rest goes through the
// library's own conversions, as it does when nothing is compiled.
import { pathToFileURL } from "node:url";
import { transformAsync } from "@solidjs/compiler";
import { parseAst } from "vite";

const elementModule = /^\.\.\/Solid\.DOM\.(HTML|SVG)\/index\.js$/;
const inBoth = new Set(["a", "script", "style", "title"]);

const isNode = (value) => typeof value?.type === "string";
const keyOf = ({ key }) => key.name ?? key.value;
const isRecord = (node) => node.type === "ObjectExpression" && node.properties.every((p) => p.type === "Property" && !p.computed);

const bodyOf = ({ body }) => (body.type === "BlockStatement" ? body.body.at(-1).argument : body);

// The elements a module defines: `var td = Solid_DOM_HTML.td(props)(children)`
// from purs, and `const td = elementImpl(false, "td", …)` from purs-backend-es.
const findElements = (program) => {
  const modules = new Map();
  const variables = new Map();
  for (const node of program.body) {
    const [, kind] = (node.type === "ImportDeclaration" && elementModule.exec(node.source.value)) || [];
    if (kind) modules.set(node.specifiers[0].local.name, kind);
    if (node.type === "VariableDeclaration") for (const { id, init } of node.declarations) variables.set(id.name, init);
  }
  const find = (node, applied = 0) => {
    if (node?.type === "Identifier" && variables.has(node.name)) return find(variables.get(node.name), applied);
    if (node?.type === "ArrowFunctionExpression" && applied > 0) return find(bodyOf(node), applied - 1);
    if (node?.type === "MemberExpression" && modules.has(node.object.name)) {
      return { tag: node.property.name.replace(/^\$\$|_$/g, ""), svg: modules.get(node.object.name) === "SVG", dictionaries: applied };
    }
    if (node?.type !== "CallExpression") return null;
    const name = node.callee.property?.name;
    const [first, second] = node.arguments;
    if (name === "elementImpl" && applied === 0) return { tag: second.value, svg: first.value, dictionaries: 2 };
    if (name === "voidElementImpl" && applied === 0) return { tag: first.value, svg: false, dictionaries: 1 };
    return find(node.callee, applied + 1);
  };
  return new Map([...variables].map(([name, init]) => [name, find(init)]).filter(([, found]) => found));
};

const toJsx = (code, { attributeName, eventName }) => {
  const program = parseAst(code);
  const elements = findElements(program);
  let compiled = 0;

  const attribute = (label, value) => {
    if (/^on[A-Z]/.test(label)) return `${eventName(label)}={$listen(${print(value)})}`;
    if ((label === "class" || label === "style") && isRecord(value)) {
      const entries = value.properties.map((p) => `${JSON.stringify(keyOf(p))}: ${p.value.type === "Literal" ? p.value.raw : `$read(${print(p.value)})`}`);
      return `${label}={{ ${entries.join(", ")} }}`;
    }
    if (value.type !== "Literal" || /^(innerHTML|srcDoc)$/.test(label) || /script:/i.test(String(value.value).replace(/[\0-\x20]/g, ""))) return null;
    if (label.startsWith("aria-")) return `${label}={${JSON.stringify(String(value.value))}}`;
    return `${label.startsWith("data-") ? label : attributeName(label)}={${value.raw}}`;
  };

  const element = (node, inSvg) => {
    if (node.type !== "CallExpression") return null;
    const isVoid = node.callee.type === "Identifier";
    const callee = isVoid ? node.callee : node.callee.callee;
    const found = callee?.type === "Identifier" && elements.get(callee.name);
    if (!found || found.dictionaries !== (isVoid ? 1 : 2)) return null;
    const { tag, svg } = found;
    if (svg && inBoth.has(tag)) return null;
    if (inSvg !== undefined && inSvg !== svg && !(svg && tag === "svg")) return null;
    const [record] = (isVoid ? node : node.callee).arguments;
    if (!isRecord(record)) return null;

    const attributes = [];
    const rest = [];
    for (const property of record.properties) {
      const text = attribute(keyOf(property), property.value);
      if (text) attributes.push(text);
      else rest.push(`${JSON.stringify(keyOf(property))}: ${print(property.value)}`);
    }
    if (rest.length > 0) attributes.unshift(`{...${callee.name}.attributes({ ${rest.join(", ")} })}`);
    compiled += 1;
    const open = `<${[tag, ...attributes].join(" ")}`;
    if (isVoid) return `${open} />`;
    return `${open}>${children(callee.name, node.arguments[0], svg)}</${tag}>`;
  };

  const children = (name, node, inSvg) => {
    if (node.type === "Literal") return `{${node.raw}}`;
    if (node.type !== "ArrayExpression" || node.elements.some((item) => item.type === "SpreadElement")) return `{/*@static*/ ${name}.children(${print(node)})}`;
    return node.elements.map((item) => element(item, inSvg) ?? `{/*@static*/ $child(${print(item)})}`).join("");
  };

  // The source of a node, with the elements in it replaced.
  const print = (node) => {
    const jsx = element(node);
    if (jsx) return `(() => ${jsx})`;
    let result = "";
    let position = node.start;
    const inner = Object.values(node).flat().filter(isNode).sort((a, b) => a.start - b.start);
    for (const child of inner) {
      if (child.start < position) continue;
      result += code.slice(position, child.start) + print(child);
      position = child.end;
    }
    return result + code.slice(position, node.end);
  };

  const result = elements.size > 0 && print(program);
  return compiled > 0 ? `import { child as $child, listen as $listen, read as $read } from "../Solid.Internal.Props/foreign.js";\n${result}` : null;
};

export const compileViews = async (code, id, options) => {
  const jsx = toJsx(code, await import(new URL("../Solid.Internal.Names/index.js", pathToFileURL(id)).href));
  return jsx && (await transformAsync(jsx, { ...options, filename: `${id}x` })).code;
};
