import { useLocation, useSearchParams } from "@solidjs/router";
import { createMemo } from "solid-js";

const sameValues = (a, b) =>
  a.every((values, i) => values.length === b[i].length && values.every((value, j) => value === b[i][j]));

export const useSearchImpl = (fields) => {
  const location = useLocation();
  // Router 2.0.1 lazily allocates location.query's field memos on an ancestor.
  // Own the declared fields here and ignore changes to unrelated parameters.
  const values = createMemo(() => {
    const params = new URLSearchParams(location.search);
    return fields.map((field) => params.getAll(field.name));
  }, { equals: sameValues });
  return { values, set: useSearchParams()[1], fields };
};

export const searchParams = (search) => () => {
  const values = search.values();
  return Object.fromEntries(search.fields.map((field, i) => [field.name, field.read(values[i])]));
};

export const setSearchImpl = (search, given, options) => {
  const params = {};
  for (const field of search.fields) {
    if (!(field.name in given)) continue;
    const written = field.write(given[field.name]);
    params[field.name] = written.length === 0 ? null : written.length === 1 ? written[0] : written;
  }
  search.set(params, options);
};
