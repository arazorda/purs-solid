import { OBSERVE } from "solid-js";

export const collectDiagnostics = () => {
  if (!OBSERVE?.diagnostics) throw new Error("not Solid's dev build: run with --conditions=development");
  const collected = [];
  const unsubscribe = OBSERVE.diagnostics.subscribe(({ code, severity, message }) => {
    if (severity !== "info") collected.push(`${code}: ${message}`);
  });
  return () => {
    unsubscribe();
    return collected;
  };
};

export const mountImpl = (render, view) => {
  const root = document.body.appendChild(document.createElement("div"));
  const dispose = render(view)(root)();
  return { root, dispose: () => { dispose(); root.remove(); } };
};

export const htmlImpl = (root) => root.innerHTML;

export const elementImpl = (selector, root) => {
  const element = root.querySelector(selector);
  if (!element) throw new Error(`no ${selector} in ${root.innerHTML}`);
  return element;
};

export const clickImpl = (element) => {
  if (typeof element.click === "function") element.click();
  else element.dispatchEvent(new MouseEvent("click", { bubbles: true, cancelable: true }));
};

export const inputImpl = (value, element) => {
  element.value = value;
  element.dispatchEvent(new Event("input", { bubbles: true }));
};
