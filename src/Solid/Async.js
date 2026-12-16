import {
  createMemo,
  isPending as solidIsPending,
  latest as solidLatest,
  refresh as solidRefresh,
  resolve as solidResolve,
  until as solidUntil,
} from "solid-js";

const toError = (error) => (error instanceof Error ? error : new Error(String(error)));

const onClient = { source: "client", encode: null, decode: null };

// With a codec, the memo holds the encoded value (what Solid serializes) and a
// second memo decodes it.
export const createAsyncImpl = (affPromise, either, options, compute) => {
  const { ssr = onClient, equals, ...rest } = options;
  const { encode, decode } = ssr;
  // Client-only values may themselves be promises. Keep them inside a
  // record all the way through the native promise and unbox on read.
  const client = ssr.source === "client";
  const pack = client ? (value) => ({ value }) : encode ?? ((value) => value);
  const sourceOptions = { ...rest, ssrSource: ssr.source };
  if ("loadingValue" in options) sourceOptions.loadingValue = pack(options.loadingValue);
  if (client) {
    sourceOptions.equals = equals === false ? false :
      (a, b) => equals === undefined ? a.value === b.value : equals(a.value, b.value);
  } else if (encode == null && equals !== undefined) sourceOptions.equals = equals;

  const source = createMemo(() => affPromise(compute(), pack), sourceOptions);
  if (client) return { value: () => source().value, refresh: { target: source, read: (box) => box.value } };
  if (decode == null) return { value: source, refresh: { target: source, read: (value) => value } };

  const read = (encoded) =>
    either((message) => {
      throw new Error(`purs-solid: could not decode server value: ${message}`);
    })((decoded) => decoded)(decode(encoded));
  const decoded = createMemo(() => ({ value: read(source()) }), {
    equals: equals === false ? false :
      (a, b) => equals === undefined ? a.value === b.value : equals(a.value, b.value),
  });
  return { value: () => decoded().value, refresh: { target: source, read } };
};

export const refreshImpl = ({ target }) => {
  // Errors surface through the graph, not here.
  solidRefresh(target).catch(() => {});
};

export const refreshPromiseImpl = ({ target, read }) => solidRefresh(target).then((result) => ({ value: read(result) }));

export const isPendingImpl = (accessor) => () => solidIsPending(accessor);

export const latestImpl = (accessor) => () => solidLatest(accessor);

export const resolveImpl = (accessor) => solidResolve(() => ({ value: accessor() }));

export const untilImpl = (options, predicate, onValue, onError) => {
  const controller = new AbortController();
  solidUntil(predicate, { ...options, signal: controller.signal }).then(onValue, (error) => {
    if (!controller.signal.aborted) onError(toError(error));
  });
  return () => controller.abort();
};
