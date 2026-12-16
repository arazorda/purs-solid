export const timerImpl = (repeat) => (ms) => (tick) => () => {
  const id = repeat ? setInterval(tick, ms) : setTimeout(tick, ms);
  return () => repeat ? clearInterval(id) : clearTimeout(id);
};

export const observeImpl = (element) => (callback) => () => {
  const observer = new ResizeObserver(([entry]) => {
    if (entry) callback({ width: entry.contentRect.width, height: entry.contentRect.height })();
  });
  observer.observe(element);
  return () => observer.disconnect();
};
