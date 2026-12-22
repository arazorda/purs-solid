import { createMemo } from "solid-js";

// `JSX` is a function that creates the nodes. A reactive one also has `read`:
// element children pass that to Solid directly, and elsewhere a memo keeps its
// errors inside the enclosing `errored`.
const hole = (read) => Object.assign(() => createMemo(read, { sync: true }), { read });

export const textImpl = (value) => (typeof value === "function" ? hole(value) : () => value);

export const reactive = (accessor) => hole(() => accessor()());

export const fragment = (items) => () => items.map((item) => item());

export const empty = () => null;
