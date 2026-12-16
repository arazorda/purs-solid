import { query as solidQuery, revalidate } from "@solidjs/router";

let nextQuery = 0;
export const queryImpl = (name, load) => solidQuery((argument) => load(argument)(), "purs-local:" + (++nextQuery) + ":" + name);

// Vite supplies the same id in both bundles. A standalone server function
// has no id, so give it process-local identity instead of sharing "undefined".
const localIds = new WeakMap();
export const queryServerImpl = (fn) => {
  if (fn.id != null) return solidQuery(fn, fn.id);
  if (!localIds.has(fn)) localIds.set(fn, "purs-unbundled:" + (++nextQuery));
  return solidQuery(fn, localIds.get(fn));
};

export const runQueryImpl = (q, argument) => Promise.resolve(q(argument));

export const prefetchImpl = (q, argument) => {
  try {
    Promise.resolve(q(argument)).catch(() => {});
  } catch {}
};

// Revalidation prefix-matches keys; the `[` keeps "user" from matching "userPosts".
export const queryKeyImpl = (q) => q.key + "[";

export const queryKeyForImpl = (q, argument) => q.keyFor(argument);

export const revalidateKeysImpl = (keys) => () => {
  revalidate(keys);
};

export const revalidateAllImpl = () => {
  revalidate();
};
