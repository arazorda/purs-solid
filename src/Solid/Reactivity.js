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
  const effect = (box) => apply(box.value);
  solidCreateEffect(
    () => ({ value: compute() }),
    onError === undefined ? effect : { effect, error: (error) => onError(toError(error))() },
    rest
  );
};

export const createRenderEffectImpl = (compute, apply) => {
  solidCreateRenderEffect(() => ({ value: compute() }), (box) => apply(box.value));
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

export const withFlushImpl = (action) => {
  let ran = false;
  const out = solidFlush(() => {
    ran = true;
    return action();
  });
  return ran ? out : action();
};
