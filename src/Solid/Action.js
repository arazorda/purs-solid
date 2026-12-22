import { action } from "solid-js";

// An `Action` is a function returning a generator, which Solid resumes inside
// the transaction after each yielded promise.
export const pureImpl = (value) => function* () {
  return value;
};

export const bindImpl = (first) => (next) => function* () {
  return yield* next(yield* first())();
};

export const liftEffectImpl = (effect) => function* () {
  return effect();
};

export const awaitImpl = (start) => function* () {
  return yield start();
};

export const actionImpl = (steps) => action(steps)();
