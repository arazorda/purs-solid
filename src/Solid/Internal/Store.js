import { markRaw } from "solid-js";

export const noPreparer = null;

// Atomic values stay raw so Solid doesn't proxy PureScript ADTs. `markRaw`
// reads a function as a class whose instances are raw.
export const atomicPreparer = (value) => {
  if (typeof value !== "function") markRaw(value);
};

export const noFields = [];

export const consField = (name) => (preparer) => (tail) =>
  preparer === null ? tail : [{ name, preparer }, ...tail];

export const recordPreparer = (fields) => {
  if (fields.length === 0) return null;
  return (record) => {
    for (const field of fields) field.preparer(record[field.name]);
  };
};

export const arrayPreparer = (element) => {
  if (element === null) return null;
  return (array) => {
    for (const item of array) element(item);
  };
};
