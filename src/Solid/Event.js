import { onCleanup } from "solid-js";

export const viewport = () => ({
  bottom: window.scrollY + window.innerHeight,
  height: document.documentElement.scrollHeight,
});

export const createTaskImpl = (policy) => () => {
  const running = new Set();
  const pending = [];
  let closed = false;
  let generation = 0;

  // Invalidate first. Aff cancelers may complete asynchronously or re-enter.
  const cancel = () => {
    const jobs = [...running];
    running.clear();
    for (const job of jobs) job.cancel?.();
  };
  onCleanup(() => {
    closed = true;
    pending.length = 0;
    cancel();
  });

  const start = ({ launch, deliver }) => {
    const job = {};
    running.add(job);
    const finish = (result) => () => {
      if (!running.has(job)) return;
      try {
        deliver(result)();
      } finally {
        running.delete(job);
        if (pending.length) queueMicrotask(drain);
      }
    };
    const stop = launch(finish)();
    if (running.has(job)) job.cancel = stop;
    else stop();
  };

  const drain = () => {
    if (!closed && !running.size && pending.length) start(pending.shift());
  };

  return (launch, deliver) => {
    if (closed) return;
    if (policy === "queue") {
      pending.push({ launch, deliver });
      drain();
    } else {
      const id = ++generation;
      if (policy === "latest") cancel();
      // A synchronous canceler can submit newer work in the same lane.
      if (!closed && generation === id) start({ launch, deliver });
    }
  };
};

export const schedule = (task) => (launch) => (deliver) => () => task(launch, deliver);
