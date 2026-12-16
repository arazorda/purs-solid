import { createContext, useContext } from "solid-js";

// Box unit, which Solid would otherwise interpret as a missing value.
export const createContextImpl = (name, value) => createContext({ value }, { name });

export const useContextImpl = (context) => useContext(context).value;
