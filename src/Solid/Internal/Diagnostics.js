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

const warn = (code, message) => {
  const diagnostic = { code, severity: "warning", message };
  if (collectors.size === 0) console.warn(message);
  for (const collected of collectors) collected.push(diagnostic);
};

const dev = OBSERVE?.diagnostics != null;
const identity = (run) => run;

// Only carry immutable labels across callbacks, never owners or application data.
let reading;
let path = [];
let serial = 0;
const within = (next, run) => {
  const previous = path;
  path = next;
  try { return run(); } finally { path = previous; }
};

export const captureCause = dev
  ? () => {
      const captured = path;
      return captured.length ? (run) => () => within(captured, run) : identity;
    }
  : () => identity;

export const traceSignal = dev
  ? (options) => (parts) => () => {
      const signal = { name: options.name || "signal#" + (++serial) };
      let last;
      return {
        get: () => {
          if (reading && last) reading(last);
          return parts.get();
        },
        set: (update) => {
          last = { stamp: ++serial, path: path.length ? [...path, signal] : [] };
          return parts.set(update);
        },
      };
    }
  : () => (parts) => () => parts;

// Follow the most recent newly-written input in each computation. Independent
// event writes break the chain. Keep the burst detector for opaque dependencies.
export const monitor = dev
  ? (options) => (label) => (compute) => (apply) => () => {
      const self = { name: options.name || label + "#" + (++serial) };
      let count = 0;
      let since = 0;
      let stamp = serial;
      let cause = [];
      let warned = false;
      return {
        compute: () => {
          const previous = reading;
          cause = [];
          reading = (input) => {
            if (input.stamp > stamp) {
              stamp = input.stamp;
              cause = input.path;
            }
          };
          try { return compute(); } finally { reading = previous; }
        },
        apply: (value) => {
          const now = Date.now();
          if (now - since >= 100) {
            since = now;
            count = 0;
          }
          if (++count === 100)
            warn("purs-solid:rapid-effect", self.name + " applied 100 times in 100 ms. Check for feedback through writes or callbacks.");
          const chain = [...cause.slice(-62), self];
          if (!warned && cause.includes(self)) {
            warned = true;
            warn("purs-solid:feedback", "Possible feedback loop: " + chain.map((item) => item.name).join(" -> "));
          }
          return within(chain, () => apply(value));
        },
      };
    }
  : () => () => (compute) => (apply) => () => ({ compute, apply });
