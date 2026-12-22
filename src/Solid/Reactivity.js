import { createEffect, createSignal } from "solid-js";

export { createMemo as createMemoImpl, createRenderEffect as createRenderEffectImpl, flush } from "solid-js";

export const createWritableMemoImpl = (compute) => {
  const [get, set] = createSignal(compute);
  return { get, set };
};

export const createEffectImpl = ({ onError, ...options }, compute, effect) => {
  createEffect(compute, onError ? { effect, error: (error) => onError(error)() } : effect, options);
};
