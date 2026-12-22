import { createOptimistic, createSignal, untrack as solidUntrack } from "solid-js";

const parts = ([get, set]) => ({ get, set });

// Solid would call a function value to compute the signal, so wrap it.
const source = (initial) => (typeof initial === "function" ? () => initial : initial);

export const createSignalImpl = (options, initial) => parts(createSignal(source(initial), options));

export const createOptimisticImpl = (initial) => parts(createOptimistic(source(initial)));

export const createOptimisticFromImpl = (accessor) => parts(createOptimistic(accessor));

// An `Accessor` is a zero-argument function, like an `Effect`.
export const get = (accessor) => accessor;

export const untrack = (accessor) => () => solidUntrack(accessor);

export const modifyImpl = (setter, update) => {
  setter((previous) => update(previous));
};
