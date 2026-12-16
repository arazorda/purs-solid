import {
  createEffect as solidCreateEffect,
  createReaction as solidCreateReaction,
  createRenderEffect as solidCreateRenderEffect,
  flush as solidFlush,
  getOwner,
  isDisposed,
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

export const createReactionImpl = (onInvalidate) => {
  const owner = getOwner();
  const track = solidCreateReaction(() => onInvalidate());
  return (source) => {
    if (owner && isDisposed(owner)) throw new Error("purs-solid: reaction used after disposal");
    track(source);
  };
};

export const trackImpl = (reaction, accessor) => {
  reaction(() => {
    accessor();
  });
};

export const flush = () => {
  solidFlush();
};

export const withFlushImpl = (action) => solidFlush(() => action());
