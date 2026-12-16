import {
  createEffect,
  createMemo,
  createRoot,
  getOwner,
  isDisposed,
  isPending as solidIsPending,
  latest as solidLatest,
  refresh as solidRefresh,
  runWithOwner,
  until as solidUntil,
} from "solid-js";

const toError = (error) => (error instanceof Error ? error : new Error(String(error)));

const onClient = { source: "client", encode: null, decode: null };

// With a codec, the memo holds the encoded value (what Solid serializes) and a
// second memo decodes it.
export const createAsyncImpl = (affPromise, either, options, compute) => {
  const owner = getOwner();
  const check = () => {
    if (owner && isDisposed(owner)) throw new Error("purs-solid: async value used after disposal");
  };
  const { ssr = onClient, equals, unobserved, ...rest } = options;
  const { encode, decode } = ssr;
  // Client-only values may themselves be promises. Keep them inside a
  // record all the way through the native promise and unbox on read.
  const client = ssr.source === "client";
  const pack = client ? (value) => ({ value }) : encode;
  const boxedEquals = equals === false ? false :
    (a, b) => a === b ? true : a == null || b == null ? false : equals === undefined ? a.value === b.value : equals(a.value, b.value);
  const sourceOptions = { ...rest, ssrSource: ssr.source };
  if ("loadingValue" in options) sourceOptions.loadingValue = pack(options.loadingValue);
  if (client) {
    if (unobserved !== undefined) sourceOptions.unobserved = unobserved;
    sourceOptions.equals = boxedEquals;
  }

  const source = createMemo(() => affPromise(compute(), pack), sourceOptions);
  if (client) return { value: () => { check(); return source().value; }, refresh: { check, target: source, read: (box) => box.value } };

  const read = (encoded) =>
    either((message) => {
      throw new Error(`purs-solid: could not decode server value: ${message}`);
    })((decoded) => decoded)(decode(encoded));
  const decodedOptions = { equals: boxedEquals };
  if (options.lazy) decodedOptions.lazy = true;
  if (unobserved !== undefined) decodedOptions.unobserved = unobserved;
  const decoded = createMemo(() => ({ value: read(source()) }), decodedOptions);
  return { value: () => { check(); return decoded().value; }, refresh: { check, target: source, read } };
};

export const refreshImpl = ({ target, check }) => {
  check();
  // Errors surface through the graph, not here.
  solidRefresh(target).catch(() => {});
};

export const refreshAffImpl = ({ target, read, check }, onValue, onError) => {
  let cancelled = false;
  try {
    check();
    solidRefresh(target).then(
      (result) => {
        if (cancelled) return;
        try {
          check();
          onValue(read(result));
        } catch (error) {
          onError(toError(error));
        }
      },
      (error) => {
        if (!cancelled) onError(toError(error));
      }
    );
  } catch (error) {
    onError(toError(error));
  }
  return () => {
    cancelled = true;
  };
};

export const isPendingImpl = (accessor) => () => solidIsPending(accessor);

export const latestImpl = (accessor) => () => solidLatest(accessor);

export const resolveImpl = (accessor, onValue, onError) => {
  let done = false;
  let stop;
  runWithOwner(null, () => {
    createRoot((dispose) => {
      stop = dispose;
      createEffect(
        () => ({ value: accessor() }),
        {
          effect: (box) => {
            if (done) return;
            done = true;
            dispose();
            queueMicrotask(() => onValue(box.value));
          },
          error: (error) => {
            if (done) return;
            done = true;
            dispose();
            queueMicrotask(() => onError(toError(error)));
          },
        }
      );
    });
  });
  return () => {
    if (!done) {
      done = true;
      stop?.();
    }
  };
};

export const untilImpl = (options, predicate, onValue, onError) => {
  const controller = new AbortController();
  solidUntil(predicate, { ...options, signal: controller.signal }).then(
    (value) => { if (!controller.signal.aborted) onValue(value); },
    (error) => { if (!controller.signal.aborted) onError(toError(error)); }
  );
  return () => controller.abort();
};
