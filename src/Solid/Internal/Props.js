import { dynamic, Namespaces, SVGElements } from "@solidjs/web";
import { createComponent } from "solid-js";

export const read = (value) => (typeof value === "function" ? value() : value);

const define = (props, name, get) => {
  Object.defineProperty(props, name, { get, enumerable: true });
};

const urls = new Set(["href", "src", "action", "formaction", "data", "poster", "cite"]);
const srcsets = new Set(["srcset", "imagesrcset"]);

const isScriptUrl = (url) => /^javascript:/i.test(String(url).replace(/[\0-\x20]/g, ""));

const withoutScript = (url) => (url == null || isScriptUrl(url) ? undefined : url);

const withoutScriptSrcSet = (value) =>
  value == null || String(value).split(",").some((part) => isScriptUrl(part)) ? undefined : value;

const nothing = () => {};

export const field = (name, toProp) => (record) => (name in record ? toProp(record[name]) : nothing);

export const bindingProp = (convert, name, value) => {
  const toValue = urls.has(name)
    ? (raw) => withoutScript(convert(raw))
    : srcsets.has(name)
      ? (raw) => withoutScriptSrcSet(convert(raw))
      : convert;
  return (props) => {
    if (typeof value === "function") define(props, name, () => toValue(value()));
    else props[name] = toValue(value);
  };
};

export const toText = (value) => (value === undefined ? undefined : String(value));

export const undefinedAttr = undefined;

export const recordProp = (name, record) => (props) => {
  define(props, name, () => Object.fromEntries(Object.entries(record).map(([key, value]) => [key, read(value)])));
};

export const listen = (handler) => (argument) => handler(argument)();

export const effectProp = (name, handler) => (props) => {
  props[name] = listen(handler);
};

const elements = new Map();

const element = (tag) => {
  if (!elements.has(tag)) elements.set(tag, dynamic(() => tag, { static: true }));
  return elements.get(tag);
};

export const child = (jsx) => jsx.read ?? jsx();

const applyFields = (props, fields, record) => {
  for (const field of fields) field(record)(props);
  return props;
};

const create = (svg, tag, fields, record, children) => () => {
  // SVG tags that also exist in HTML (`a`, `title`) need the namespace.
  const props = applyFields(svg && !SVGElements.has(tag) ? { xmlns: Namespaces.svg } : {}, fields, record);
  if (children.length > 0) props.children = children.length === 1 ? child(children[0]) : children.map(child);
  return createComponent(element(tag), props);
};

export const elementImpl = (svg, tag, fields, toChildren) => (record) => (content) =>
  create(svg, tag, fields, record, toChildren(content));

export const voidElementImpl = (tag, fields) => (record) => create(false, tag, fields, record, []);

// For `vite/views.mjs`: the parts of an element that it can't read from the
// source, without the code that creates one.
export const parts = (fields, toChildren) => ({
  attributes: (record) => applyFields({}, fields, record),
  children: (content) => toChildren(content).map(child),
});

export const typedParts = ({ props }) =>
  Object.assign(({ toChildren }) => parts(props, toChildren), parts(props));
