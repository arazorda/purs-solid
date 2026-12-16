import { action as solidAction, affects as solidAffects, createOptimistic as solidCreateOptimistic } from "solid-js";

export const affectsImpl = ({ target, check }) => {
  check();
  solidAffects(target);
};

export const actionImpl = (eliminate) => (start) => (steps) => {
  const done = (value) => ({ tag: "done", value });
  const write = (effect) => ({ tag: "write", effect });
  const wait = (aff) => ({ tag: "await", aff });

  const run = solidAction(function* ({ input, state }) {
    let step = steps(input);
    for (;;) {
      if (state.cancelled) throw state.cancelled;
      const next = eliminate(done)(write)(wait)(step);
      if (next.tag === "done") return next.value;
      if (next.tag === "write") step = next.effect();
      else step = yield new Promise((resolve, reject) => {
        state.reject = reject;
        state.stop = start(next.aff)((value) => () => resolve(value))((error) => () => reject(error))();
      });
    }
  });

  return (input) => (success) => (failure) => () => {
    const state = {};
    run({ input, state }).then((value) => success(value)(), (error) => failure(error)());
    return () => {
      state.cancelled = new Error("Transaction cancelled");
      state.reject?.(state.cancelled);
      state.stop?.();
    };
  };
};

// Boxed so Solid doesn't treat function values as compute/updater functions.
const box = (value) => ({ value });

const boxedOptions = (options) => {
  const { equals } = options;
  return {
    ...options,
    equals: equals === false ? false : equals === undefined ? (a, b) => a.value === b.value : (a, b) => equals(a.value, b.value),
  };
};

export const createOptimisticImpl = (options, initial) => {
  const [get, set] = solidCreateOptimistic(box(initial), boxedOptions(options));
  return { get: () => get().value, set };
};

export const createOptimisticFromImpl = (options, source) => {
  const [get, set] = solidCreateOptimistic(() => box(source()), boxedOptions(options));
  return { get: () => get().value, set };
};

export const setOptimisticImpl = (setter) => (value) => () => {
  setter(() => box(value));
};

export const modifyOptimisticImpl = (setter) => (f) => () => {
  setter((previous) => box(f(previous.value)));
};
