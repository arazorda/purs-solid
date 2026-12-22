import { createOptimistic, createSignal, untrack as solidUntrack } from "solid-js";

const parts = ([get, set]) => ({ get, set });

// Solid would call a function value to compute the signal, so wrap it.
const source = (initial) => (typeof initial === "function" ? () => initial : initial);

export const createSignalImpl = (options, initial) => parts(createSignal(source(initial), options));

export const createOptimisticImpl = (options, initial) => parts(createOptimistic(source(initial), options));

export const createOptimisticFromImpl = (options, accessor) => parts(createOptimistic(accessor, options));

// An `Accessor` is a zero-argument function, like an `Effect`.
export const get = (accessor) => accessor;

export const untrack = (accessor) => () => solidUntrack(accessor);

export const modifyImpl = (setter, update) => {
  setter((previous) => update(previous));
};
