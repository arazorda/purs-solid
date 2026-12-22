import { createComponent, createContext as solidCreateContext, useContext } from "solid-js";

// Boxed because Solid reads `undefined` (`unit`) as a missing value.
export const createContext = (value) => solidCreateContext({ value });

export const createRequiredContext = (name) => solidCreateContext(undefined, { name });

export const useContextImpl = (context) => useContext(context).value;

export const provideImpl = (context, value, content) => () =>
  createComponent(context, {
    value: { value },
    get children() {
      return content();
    },
  });
