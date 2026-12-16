export const randomImpl = () => Math.random();

export const onHashChangeImpl = (callback) => () => {
  const send = () => callback(window.location.hash)();
  send();
  window.addEventListener("hashchange", send);
  return () => window.removeEventListener("hashchange", send);
};

export const nowImpl = () =>
  typeof performance !== "undefined" && typeof performance.now === "function"
    ? performance.now()
    : Date.now();

export const onAnimationFrameImpl = (callback) => () => {
  let active = true;
  let id = 0;
  const step = (timestamp) => {
    if (!active) return;
    callback(timestamp)();
    if (active) id = requestAnimationFrame(step);
  };
  id = requestAnimationFrame(step);
  return () => {
    active = false;
    cancelAnimationFrame(id);
  };
};

export const idleImpl = (onReady) => () => {
  if (typeof requestIdleCallback === "function") {
    const id = requestIdleCallback(() => onReady());
    return () => cancelIdleCallback(id);
  }
  const id = setTimeout(() => onReady(), 0);
  return () => clearTimeout(id);
};
