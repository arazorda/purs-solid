import { clientOnly as solidClientOnly } from "@solidjs/web";
import { createComponent, createMemo, lazy as solidLazy } from "solid-js";

export { createUniqueId as createUniqueIdImpl } from "solid-js";

export const componentImpl = (render, props) => () => createComponent((props) => render(props)()(), props);

// `purs-solid/vite` replaces the argument with `{ load, name }`. Without it the
// component is already loaded.
const deferred = (create, options) => (source) => {
  const { load, name } = typeof source === "function" ? { load: async () => ({ source }), name: "source" } : source;
  const component = create(load, { ...options, export: name });
  // The loaded component returns a `JSX`, which still has to be run.
  return (props) => () => {
    const loaded = createComponent(component, props);
    return createMemo(() => loaded()(), { sync: true });
  };
};

export const lazy = deferred(solidLazy);

export const clientOnly = (source) => {
  const component = deferred(solidClientOnly, { lazy: true })(source);
  return (fallback) => (props) => component({ ...props, fallback });
};
