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
      if (next.tag === "done") return { value: next.value };
      if (next.tag === "write") step = next.effect();
      else step = yield new Promise((resolve, reject) => {
        const clear = () => {
          state.reject = null;
          state.stop = null;
        };
        state.reject = (error) => {
          clear();
          reject(error);
        };
        state.stop = start(next.aff)((value) => () => {
          clear();
          resolve(value);
        })((error) => () => {
          clear();
          reject(error);
        })();
      });
    }
  });

  return (input) => (success) => (failure) => () => {
    const state = {};
    run({ input, state }).then(
      (result) => { if (!state.cancelled) success(result.value)(); },
      (error) => { if (!state.cancelled) failure(error)(); }
    );
    return () => {
      state.cancelled = new Error("Transaction cancelled");
      const stop = state.stop;
      const reject = state.reject;
      state.stop = null;
      state.reject = null;
      reject?.(state.cancelled);
      stop?.();
    };
  };
};

// Boxed so Solid doesn't treat function values as compute/updater functions.
const box = (value) => ({ value });

const boxedOptions = (options) => {
  const { equals } = options;
  return {
    ...options,
    equals: equals === false ? false : (a, b) =>
      a === b ? true : a == null || b == null ? false : equals === undefined ? a.value === b.value : equals(a.value, b.value),
  };
};

export const createOptimisticImpl = (options, initial) => {
  const [get, set] = solidCreateOptimistic(box(initial), boxedOptions(options));
  return { get: () => get().value, set: { get, set } };
};

export const createOptimisticFromImpl = (options, source) => {
  const [get, set] = solidCreateOptimistic(() => box(source()), boxedOptions(options));
  return { get: () => get().value, set: { get, set } };
};

export const setOptimisticImpl = ({ set }) => (value) => () => {
  set(() => box(value));
};

export const modifyOptimisticImpl = ({ get, set }) => (f) => () => {
  set((previous) => box(f(previous === undefined ? get().value : previous.value)));
};
