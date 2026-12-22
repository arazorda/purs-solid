import { Portal } from "@solidjs/web";
import { createComponent, Errored, For, Hydration, Loading, Match, NoHydration, Repeat, Reveal, Show, Switch } from "solid-js";

// Accessors and `JSX` are zero-argument functions, so they serve as getters.
const create = (component, getters, props) => () => {
  const descriptors = Object.entries(getters).map(([name, get]) => [name, { get, enumerable: true }]);
  return createComponent(component, Object.defineProperties({ ...props }, Object.fromEntries(descriptors)));
};

export const showImpl = (when, fallback, render) =>
  create(Show, { when, fallback }, { children: (value) => render(value)() });

export const matchImpl = (when, render) =>
  create(Match, { when }, { children: (value) => render(value)() });

export const switchImpl = (branches, fallback) =>
  create(Switch, { fallback, children: () => branches.map((branch) => branch()) }, {});

export const forImpl = (keyed, each, fallback, render) =>
  create(For, { each, fallback }, { keyed, children: (item, index) => render(item)(index)() });

export const repeatImpl = (options, count, render) => {
  const { fallback, ...rest } = options;
  const getters = fallback ? { count, fallback } : { count };
  return create(Repeat, getters, { ...rest, children: (index) => render(index)() });
};

export const loadingImpl = (on, fallback, children) => create(Loading, { on, fallback, children });

// Any read of an async store waits for its first load.
export const ready = (store) => () => Reflect.has(store(), "") || true;

const toError = (error) => (error instanceof Error ? error : new Error(String(error)));

export const erroredImpl = (render, children) =>
  create(Errored, { children }, { fallback: (error, reset) => render(() => toError(error()))(reset)() });

export const revealImpl = (options, order, children) => create(Reveal, { children }, { ...options, order });

export const portal = (children) => create(Portal, { children });

export const portalToImpl = (mount, children) => create(Portal, { children }, { mount });

export const noHydration = (children) => create(NoHydration, { children });

export const hydration = (children) => create(Hydration, { children });
