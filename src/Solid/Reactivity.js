import { createEffect, createReaction, createRenderEffect, createSignal } from "solid-js";

export { createMemo as createMemoImpl, flush } from "solid-js";

export const createWritableMemoImpl = (compute, options) => {
  const [get, set] = createSignal(compute, options);
  return { get, set };
};

const toError = (error) => (error instanceof Error ? error : new Error(String(error)));

export const createEffectImpl = ({ onError, ...options }, compute, effect) => {
  createEffect(compute, onError ? { effect, error: (error) => onError(toError(error))() } : effect, options);
};

export const createRenderEffectImpl = (options, compute, effect) => {
  createRenderEffect(compute, effect, options);
};

export const createReactionImpl = (onInvalidate) => {
  const track = createReaction(() => { onInvalidate(); });
  return (accessor) => () => { track(accessor); };
};
