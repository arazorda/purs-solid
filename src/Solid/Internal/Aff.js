import { onCleanup } from "solid-js";

// The promise resolves with `settle(result)`.
export const affPromiseImpl = (start) => (aff, settle) =>
  new Promise((resolve, reject) => {
    let done = false;
    const once = (finish) => (value) => () => {
      if (done) return;
      done = true;
      finish(value);
    };
    const cancel = start(aff)(once((result) => {
      try {
        resolve(settle(result));
      } catch (error) {
        reject(error);
      }
    }))(once(reject))();
    if (!done) {
      onCleanup(() => {
        if (!done) {
          done = true;
          cancel();
        }
      });
    }
  });
