const whenIdle = globalThis.requestIdleCallback ?? setTimeout;

// 0.8 ms of blocking work while the browser is idle.
export const slowly = (value) => () =>
  new Promise((resolve) => {
    whenIdle(() => {
      const end = performance.now() + 0.8;
      while (performance.now() < end);
      resolve(value);
    });
  });

export const onFrame = (callback) => () => {
  let handle = requestAnimationFrame(function frame(time) {
    callback(time)();
    handle = requestAnimationFrame(frame);
  });
  return () => cancelAnimationFrame(handle);
};
