export { onSettled as onSettledImpl } from "solid-js";

// Each invocation owns one cleanup stack. Drain it even if acquisition
// or an earlier cleanup throws. Solid may call the returned disposer twice.
export const runManagedImpl = (run) => () => {
  const stack = [];
  const release = () => {
    const errors = [];
    while (stack.length) {
      try { stack.pop()(); } catch (error) { errors.push(error); }
    }
    if (errors.length) throw new AggregateError(errors, "Resource cleanup failed");
  };
  try {
    run((cleanup) => () => { stack.push(cleanup); })();
  } catch (error) {
    try { release(); } catch (cleanup) {
      throw new AggregateError([error, cleanup], "Resource acquisition failed");
    }
    throw error;
  }
  return stack.length ? release : undefined;
};
