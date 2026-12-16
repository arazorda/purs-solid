import {
  createEffect as solidCreateEffect,
  createReaction as solidCreateReaction,
  createRenderEffect as solidCreateRenderEffect,
  flush as solidFlush,
} from "solid-js";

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
