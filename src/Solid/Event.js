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
    const errors = [];
    for (const job of jobs) {
      try { job.cancel?.(); } catch (error) { errors.push(error); }
    }
    if (errors.length === 1) throw errors[0];
    if (errors.length > 1) throw new AggregateError(errors, "Event task cancellation failed");
  };
  onCleanup(() => {
    closed = true;
    pending.length = 0;
    cancel();
  });

  const start = ({ launch, deliver }) => {
    const job = { done: false };
    running.add(job);
    const finish = (result) => () => {
      if (!running.has(job)) return;
      job.done = true;
      running.delete(job);
      try {
        deliver(result)();
      } finally {
        if (pending.length) queueMicrotask(drain);
      }
    };
    let stop;
    try {
      stop = launch(finish)();
    } catch (error) {
      job.done = true;
      running.delete(job);
      if (pending.length) queueMicrotask(drain);
      throw error;
    }
    if (running.has(job)) job.cancel = stop;
    else if (!job.done) stop();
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
