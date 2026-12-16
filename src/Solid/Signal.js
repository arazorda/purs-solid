import { createSignal as solidCreateSignal, untrack } from "solid-js";

// Solid treats function values as compute functions / updaters, so box them
// and compare the boxed values, never the boxes (every write makes a new box).
export const createSignalImpl = (options, initial) => {
  if (typeof initial !== "function") {
    const [get, set] = solidCreateSignal(initial, options);
    return { get, set };
  }

  const { equals } = options;
  const [getBox, setBox] = solidCreateSignal(
    { value: initial },
    { ...options, equals: equals === false ? false : equals === undefined ? (a, b) => a.value === b.value : (a, b) => equals(a.value, b.value) }
  );

  const get = () => getBox().value;
  const set = (update) => setBox((box) => ({ value: update(box.value) }));
  set._boxed = true;

  return { get, set };
};

// Avoid allocating an updater closure for non-function values on unboxed signals.
export const setImpl = (setter, value) => {
  if (!setter._boxed && typeof value !== "function") setter(value);
  else setter(() => value);
};

export const modifyImpl = (setter, update) => {
  let written;
  setter((previous) => (written = update(previous)));
  return written;
};

// Untracked committed read: never subscribes even if invoked under an observer.
export const getCommitted = (accessor) => () => untrack(accessor);
