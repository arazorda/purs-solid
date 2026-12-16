import { OBSERVE } from "solid-js";

const collectors = new Set();

export const collectDiagnostics = () => {
  if (OBSERVE?.diagnostics == null) throw new Error("Solid dev build not loaded: run with --conditions=development");
  const collected = [];
  collectors.add(collected);
  const unsubscribe = OBSERVE.diagnostics.subscribe((event) => {
    collected.push({ code: String(event.code), severity: String(event.severity), message: String(event.message) });
  });
  return () => {
    unsubscribe();
    collectors.delete(collected);
    return collected;
  };
};

export const ignoreDiagnostic = (code) => () => {
  for (const collected of collectors) {
    for (let i = collected.length - 1; i >= 0; i -= 1) if (collected[i].code === code) collected.splice(i, 1);
  }
};

// The same harness sees Solid's diagnostics and the binding's own warnings.
export const monitor = (label) => (apply) => {
  if (OBSERVE?.diagnostics == null) return apply;
  let count = 0;
  let since = 0;
  return (value) => {
    const now = Date.now();
    if (now - since >= 100) {
      since = now;
      count = 0;
    }
    if (++count === 100) {
      const diagnostic = {
        code: "purs-solid:rapid-effect",
        severity: "warning",
        message: label + " applied 100 times in 100 ms. Check for feedback through writes or callbacks.",
      };
      if (collectors.size === 0) console.warn(diagnostic.message);
      for (const collected of collectors) collected.push(diagnostic);
    }
    return apply(value);
  };
};
