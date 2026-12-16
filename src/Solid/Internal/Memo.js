import { createMemo as solidCreateMemo, createSignal as solidCreateSignal, getOwner, isDisposed } from "solid-js";

// Closures and DOM handlers can outlive the view that captured a memo.
const guard = () => {
  const owner = getOwner();
  return () => {
    if (owner && isDisposed(owner)) throw new Error("purs-solid: memo used after its owner was disposed");
  };
};

export const guardSignalImpl = (get, set) => {
  const check = guard();
  return {
    get: () => { check(); return get(); },
    set: (update) => { check(); return set(update); },
  };
};

// Synchronous memos can carry promises or async iterables as ordinary data.
// Box them so Solid never assimilates the result. Compare original values.
const boxedOptions = ({ equals, ...options }) => ({
  ...options,
  equals: equals === false ? false : (a, b) =>
    a === b ? true : a == null || b == null ? false : equals === undefined ? a.value === b.value : equals(a.value, b.value),
});

export const createMemoImpl = (options, compute) => {
  const check = guard();
  const memo = solidCreateMemo(() => ({ value: compute() }), boxedOptions(options));
  return () => { check(); return memo().value; };
};

export const createWritableMemoImpl = (options, compute) => {
  const check = guard();
  const [getBox, setBox] = solidCreateSignal(() => ({ value: compute() }), boxedOptions(options));
  let initialized = !options.lazy;
  const set = (update) => {
    check();
    if (!initialized) {
      getBox();
      initialized = true;
    }
    setBox((box) => ({ value: update.length === 0 ? update() : update(box.value) }));
  };
  set._boxed = true;

  return {
    get: () => { check(); initialized = true; return getBox().value; },
    set,
  };
};
