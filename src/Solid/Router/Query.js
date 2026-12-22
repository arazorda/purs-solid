import { query, revalidate } from "@solidjs/router";

export const queryImpl = (name, load) => query((argument) => load(argument)(), name);

// `purs-solid/vite` gives the function the same id on the server and the client.
export const queryServerImpl = (fn) => query(fn, fn.id);

export const runQueryImpl = async (query, argument) => query(argument);

// Solid matches keys by prefix; the bracket keeps "user" from matching "users".
export const queryKeyImpl = (query) => `${query.key}[`;

export const revalidateImpl = (keys) => {
  revalidate(keys);
};
