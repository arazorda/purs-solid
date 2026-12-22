import { createComponent } from "solid-js";

export const jsField = (reactive, name, value) =>
  [name, reactive ? { get: value, enumerable: true } : { value, enumerable: true }];

export const jsElementImpl = (component, fields) => () =>
  createComponent(component, Object.defineProperties({}, Object.fromEntries(fields)));
