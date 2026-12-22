// Compiles the elements in compiled PureScript with Solid's JSX compiler.
//
// `H.td { class: "a", title } [ x ]` becomes `<td class="a" {...title}>{x}</td>`.
// Only what's literal in the source is read here. The rest goes through the
// library's own conversions, as it does when nothing is compiled. They're kept in
// `td$parts`, so that the bundler can drop `td` and the code it needs.
import { pathToFileURL } from "node:url";
import { transformAsync } from "@solidjs/compiler";
import { parseAst } from "vite";

const elementModule = /^\.\.\/Solid\.DOM\.(HTML|SVG)\/index\.js$/;
const inBoth = new Set(["a", "script", "style", "title"]);
const voids = new Set(["area", "base", "br", "col", "command", "embed", "hr", "img", "input", "link", "meta", "param", "source", "track", "wbr"]);

const isNode = (value) => typeof value?.type === "string";
const keyOf = ({ key }) => key.name ?? key.value;
const isRecord = (node) => node.type === "ObjectExpression" && node.properties.every((p) => p.type === "Property" && !p.computed);

const bodyOf = ({ body }) => (body.type === "BlockStatement" ? body.body.at(-1)?.argument : body);

// The elements a module defines: `var td = Solid_DOM_HTML.td(props)(children)`
// from purs, and `const td = elementImpl(false, "td", …)` from purs-backend-es.
// `missing` counts the dictionaries that a definition still has to be given.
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
    if (node?.type === "ArrowFunctionExpression") {
      const body = bodyOf(node);
      if (applied > 0) return find(body, applied - 1);
      return body?.callee?.property?.name === "elementImpl" ? { ...find(body), missing: 1 } : null;
    }
    if (node?.type === "MemberExpression" && modules.has(node.object.name)) {
      const tag = node.property.name.replace(/^\$\$|_$/g, "");
      const svg = modules.get(node.object.name) === "SVG";
      const missing = (!svg && voids.has(tag) ? 1 : 2) - applied;
      return missing < 0 || applied === 0 ? null : { tag, svg, missing, leaf: node };
    }
    if (node?.type !== "CallExpression") return null;
    const name = node.callee.property?.name;
    const [first, second] = node.arguments;
    if (name === "elementImpl" && applied === 0) return { tag: second.value, svg: first.value, missing: 0, leaf: node };
    if (name === "voidElementImpl" && applied === 0) return { tag: first.value, svg: false, missing: 0, leaf: node };
    return find(node.callee, applied + 1);
  };
  return new Map([...variables].map(([name, init]) => [name, find(init)]).filter(([, found]) => found));
};

// The bindings that are an element, or a function from props to one.
export const findViews = (program) => {
  const elements = findElements(program);
  const isElement = (node, applied = 0) => {
    if (node?.type === "CallExpression") return isElement(node.callee, applied + 1);
    const found = node?.type === "Identifier" && elements.get(node.name);
    return !!found && found.missing === 0 && applied === (!found.svg && voids.has(found.tag) ? 1 : 2);
  };
  const views = new Map();
  for (const { declarations = [] } of program.body) {
    for (const { id, init } of declarations) {
      if (isElement(init)) views.set(id.name, "setup");
      if (init?.type === "FunctionExpression" && init.params.length === 1 && isElement(bodyOf(init))) views.set(id.name, "component");
    }
  }
  return views;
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

  // `content` is the source of the children of an element that isn't given any.
  const element = (node, inSvg, content) => {
    if (node.type !== "CallExpression") return null;
    const attributesOnly = node.callee.type === "Identifier";
    const callee = attributesOnly ? node.callee : node.callee.callee;
    const found = callee?.type === "Identifier" && elements.get(callee.name);
    if (!found || found.missing > 0) return null;
    const { tag, svg } = found;
    const isVoid = !svg && voids.has(tag);
    if (isVoid ? !attributesOnly || content : attributesOnly !== !!content) return null;
    if (svg && inBoth.has(tag) && !inSvg) return null;
    if (inSvg !== undefined && inSvg !== svg && !(svg && tag === "svg")) return null;
    const [record] = (attributesOnly ? node : node.callee).arguments;
    const parts = `${callee.name}$parts`;

    const attributes = !isRecord(record) ? [`{...${parts}.attributes(${print(record)})}`] : record.properties.map(({ key, value }) => {
      const label = keyOf({ key });
      const name = /^(data-|aria-|innerHTML$)/.test(label) ? label : attributeName(label);
      return attribute(label, value) ?? `${name}={${parts}.attributes({ ${JSON.stringify(label)}: ${print(value)} })[${JSON.stringify(name)}]}`;
    });
    compiled += 1;
    const open = `<${[tag, ...attributes].join(" ")}`;
    if (isVoid) return `${open} />`;
    return `${open}>${content ? `{/*@static*/ ${parts}.children(${content})}` : children(parts, node.arguments[0], svg)}</${tag}>`;
  };

  const children = (parts, node, inSvg) => {
    if (node.type === "Literal") return `{${node.raw}}`;
    if (node.type !== "ArrayExpression" || node.elements.some((item) => item.type === "SpreadElement")) return `{/*@static*/ ${parts}.children(${print(node)})}`;
    return node.elements.map((item) => element(item, inSvg) ?? `{/*@static*/ $child(${print(item)})}`).join("");
  };

  // The source of a node, with the elements in it replaced.
  const print = (node) => {
    const jsx = element(node);
    if (jsx) return `(() => ${jsx})`;
    const partial = element(node, undefined, "$content");
    if (partial) return `(($content) => () => ${partial})`;
    if (node.type === "VariableDeclarator" && elements.has(node.id.name)) return `${code.slice(node.start, node.end)}, ${node.id.name}$parts = /* #__PURE__ */ ${partsOf(node.init, elements.get(node.id.name))}`;
    return printWith(print, node);
  };

  const printWith = (print, node) => {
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

  // An element's definition, with `parts` in place of the function that creates it.
  const partsOf = (node, found) => {
    if (node === found.leaf) return node.type === "CallExpression" ? `$parts(${node.arguments.slice(node.arguments.length / 2).map((argument) => code.slice(argument.start, argument.end)).join(", ")})` : "$typedParts";
    if (node.type === "Identifier" && elements.has(node.name)) return `${node.name}$parts`;
    return printWith((child) => partsOf(child, found), node);
  };

  const result = elements.size > 0 && print(program);
  return compiled > 0 ? `import { child as $child, listen as $listen, parts as $parts, read as $read, typedParts as $typedParts } from "../Solid.Internal.Props/foreign.js";\n${result}` : null;
};

export const compileViews = async (code, id, options) => {
  const jsx = toJsx(code, await import(new URL("../Solid.Internal.Names/index.js", pathToFileURL(id)).href));
  return jsx && (await transformAsync(jsx, { ...options, filename: `${id}x` })).code;
};
