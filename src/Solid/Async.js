import { createDeferred, createMemo, isPending, latest, refresh, until } from "solid-js";

export { resolve as resolveImpl } from "solid-js";

export const createAsyncImpl = ({ onClient, options, deferred }, run) => {
  const { ssr: { encode, decode } = onClient, equals, ...rest } = options;
  const create = deferred ? createDeferred : createMemo;
  // Solid sends the value of the memo that loads, so that one holds the encoded
  // form. A client-only memo can't be read by another one on the server.
  const source = create(() => run(encode)(), decode ? { ...rest, ssrSource: "server" } : { ...rest, equals, ssrSource: "client" });
  const value = decode ? createMemo(() => decode(source())(), { equals }) : source;
  // Errors surface where the value is read.
  return { value, refresh: () => { refresh(source).catch(() => {}); } };
};

export const createAsyncInitialImpl = ({ onClient, options, initial }, run) => {
  const { ssr: { encode, decode } = onClient, equals, ...rest } = options;
  const loadingValue = decode ? encode(initial) : initial;
  const source = createMemo(
    () => run(encode)(),
    decode
      ? { ...rest, ssrSource: "server", loadingValue }
      : { ...rest, equals, ssrSource: "client", loadingValue }
  );
  const value = decode ? createMemo(() => decode(source())(), { equals }) : source;
  return { value, refresh: () => { refresh(source).catch(() => {}); } };
};

export const isPendingImpl = (accessor) => () => isPending(accessor);

export const latestImpl = (accessor) => () => latest(accessor);

export const untilImpl = (options, predicate) => until(predicate, options);
