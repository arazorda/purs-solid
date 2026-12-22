// Runs in the browser under `vite dev`, for the modules changed by `hot.mjs`.
// Solid's own refresh runtime replaces the components.
import { createComponent } from "solid-js";
import { $$component, $$refresh, $$registry } from "solid-js/refresh";

// A module that ran again is a new object, with the values that didn't change.
const same = (a, b) => a === b || (Object.keys(a).length === Object.keys(b).length && Object.keys(a).every((key) => a[key] === b[key]));

export const hotModule = (hot) => {
  const data = hot.data;
  data.bindings ??= new Map();
  data.components ??= new Map();
  const registry = $$registry();

  // Keeps the value from the last run, unless its source or an import changed.
  const define = (kind, name, signature, imports, create, exported) => {
    const old = data.bindings.get(name);
    if (old && old.kind === kind && old.signature === signature && old.imports.every((module, i) => same(module, imports[i]))) return old;
    if (old && exported && (kind === "value" || old.kind !== kind)) data.changed = true;
    const binding = { kind, signature, imports, value: create(), version: (old?.version ?? 0) + 1 };
    data.bindings.set(name, binding);
    return binding;
  };

  const component = (kind, toView) => (...args) => {
    const [name] = args;
    const { value, version } = define(kind, ...args);
    const proxy = $$component(registry, name, ({ props }) => (kind === "setup" ? value : value(props))(), { signature: String(version) });
    // Solid updates the first proxy, so the first view stays valid.
    if (data.components.get(name)?.kind !== kind) data.components.set(name, { kind, view: toView(proxy) });
    return data.components.get(name).view;
  };

  return {
    value: (...args) => define("value", ...args).value,
    setup: component("setup", (proxy) => () => createComponent(proxy, {})),
    component: component("component", (proxy) => (props) => () => createComponent(proxy, { props })),
    accept() {
      $$refresh("vite", hot, registry);
      // The modules that import a changed value have to run again too.
      return () => {
        if (data.changed) hot.invalidate();
        data.changed = false;
      };
    },
  };
};
