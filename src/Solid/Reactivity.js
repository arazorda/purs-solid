import {
  createEffect as solidCreateEffect,
  createMemo as solidCreateMemo,
  createReaction as solidCreateReaction,
  createRenderEffect as solidCreateRenderEffect,
  createSignal as solidCreateSignal,
  flush as solidFlush,
} from "solid-js";

// Synchronous memos can carry promises or async iterables as ordinary data.
// Box them so Solid never assimilates the result. Compare original values.
const boxedOptions = ({ equals, ...options }) => ({
  ...options,
  equals: equals === false ? false : (a, b) => equals === undefined ? a.value === b.value : equals(a.value, b.value),
});

export const createMemoImpl = (options, compute) => {
  const memo = solidCreateMemo(() => ({ value: compute() }), boxedOptions(options));
  return () => memo().value;
};

export const createWritableMemoImpl = (options, compute) => {
  const [getBox, setBox] = solidCreateSignal(() => ({ value: compute() }), boxedOptions(options));

  return {
    get: () => getBox().value,
    set: (update) => setBox((box) => ({ value: update(box.value) })),
  };
};

const toError = (error) =>
  error instanceof Error ? error : new Error(String(error));

export const createEffectImpl = (options, compute, apply) => {
  const { onError, ...rest } = options;
  const effect = (value) => apply(value);
  solidCreateEffect(
    () => compute(),
    onError === undefined ? effect : { effect, error: (error) => onError(toError(error))() },
    rest
  );
};

export const createRenderEffectImpl = (compute, apply) => {
  solidCreateRenderEffect(() => compute(), (value) => apply(value));
};

export const createReactionImpl = (onInvalidate) =>
  solidCreateReaction(() => {
    onInvalidate();
  });

export const trackImpl = (reaction, accessor) => {
  reaction(() => {
    accessor();
  });
};

export const flush = () => {
  solidFlush();
};

export const withFlushImpl = (action) => solidFlush(() => action());
