import { Portal } from "@solidjs/web";
import { createComponent, Errored, For, Hydration, Loading, NoHydration, Repeat, Reveal, Show } from "solid-js";

// Accessors and `JSX` are zero-argument functions, so they serve as getters.
const create = (component, getters, props) => () => {
  const descriptors = Object.entries(getters).map(([name, get]) => [name, { get, enumerable: true }]);
  return createComponent(component, Object.defineProperties({ ...props }, Object.fromEntries(descriptors)));
};

export const showImpl = (when, fallback, render) =>
  create(Show, { when, fallback }, { children: (value) => render(value)() });

export const forImpl = (keyed, each, render) => create(For, { each }, { keyed, children: (item) => render(item)() });

export const repeatImpl = (count, render) => create(Repeat, { count }, { children: (index) => render(index)() });

export const loadingImpl = (on, fallback, children) => create(Loading, { on, fallback, children });

// Any read of an async store waits for its first load.
export const ready = (store) => () => Reflect.has(store(), "") || true;

const toError = (error) => (error instanceof Error ? error : new Error(String(error)));

export const erroredImpl = (render, children) =>
  create(Errored, { children }, { fallback: (error, reset) => render(() => toError(error()))(reset)() });

export const revealImpl = (order, children) => create(Reveal, { children }, { order });

export const portal = (children) => create(Portal, { children });

export const noHydration = (children) => create(NoHydration, { children });

export const hydration = (children) => create(Hydration, { children });
