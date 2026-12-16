import { markRaw } from "solid-js";

export const noPreparer = null;

// Atomic values stay raw so Solid doesn't proxy PureScript ADTs.
// For class instances (ADTs), mark the constructor once so we never bloat
// Solid's rawValues WeakSet. For plain objects/arrays wrapped in an opaque
// newtype, clone before markRaw so shared PureScript records aren't poisoned.
export const atomicPreparer = (value) => {
  if (value === null || typeof value !== "object") return value;
  const proto = Object.getPrototypeOf(value);
  if (proto && proto !== Object.prototype && proto !== Array.prototype && typeof proto.constructor === "function") {
    markRaw(proto.constructor);
    return value;
  }
  const clone = Array.isArray(value) ? value.slice() : { ...value };
  markRaw(clone);
  return clone;
};

export const noFields = [];

export const consField = (name) => (preparer) => (tail) =>
  preparer === null ? tail : [{ name, preparer }, ...tail];

export const recordPreparer = (fields) => {
  if (fields.length === 0) return null;
  return (record) => {
    let out = record;
    for (let i = 0; i < fields.length; i += 1) {
      const field = fields[i];
      const prev = record[field.name];
      const next = field.preparer(prev);
      if (next !== prev) {
        if (out === record) out = { ...record };
        out[field.name] = next;
      }
    }
    return out;
  };
};

export const arrayPreparer = (element) => {
  if (element === null) return null;
  return (array) => {
    let out = array;
    for (let i = 0; i < array.length; i += 1) {
      const prev = array[i];
      const next = element(prev);
      if (next !== prev) {
        if (out === array) out = array.slice();
        out[i] = next;
      }
    }
    return out;
  };
};
