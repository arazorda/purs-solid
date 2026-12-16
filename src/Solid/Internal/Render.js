import { createContext } from "solid-js";

// Only the handle is shared between requests. Each render provides its own snapshot.
export const context = createContext({
  get value() { throw new Error("Solid.Render requires a surrounding Solid.Application"); }
}, { name: "purs-solid render inputs" });

export const capture = () => {
  const { locale, timeZone } = Intl.DateTimeFormat().resolvedOptions();
  return { now: new Date().toISOString(), locale, timeZone, seed: crypto.getRandomValues(new Int32Array(1))[0], flags: [] };
};

export const valid = ({ now, locale, timeZone }) => {
  try {
    if (!timeZone || new Date(now).toISOString() !== now) return false;
    new Intl.DateTimeFormat(locale, { timeZone });
    return true;
  } catch {
    return false;
  }
};
