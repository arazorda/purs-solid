import { createMemo, isPending, latest, refresh } from "solid-js";

export { resolve as resolveImpl } from "solid-js";

export const createAsyncImpl = ({ onClient, options }, run) => {
  const { ssr: { encode, decode } = onClient, equals, ...rest } = options;
  // Solid sends the value of the memo that loads, so that one holds the encoded
  // form. A client-only memo can't be read by another one on the server.
  const source = createMemo(() => run(encode)(), decode ? { ...rest, ssrSource: "server" } : { ...rest, equals, ssrSource: "client" });
  const value = decode ? createMemo(() => decode(source())(), { equals }) : source;
  // Errors surface where the value is read.
  return { value, refresh: () => { refresh(source).catch(() => {}); } };
};

export const isPendingImpl = (accessor) => () => isPending(accessor);

export const latestImpl = (accessor) => () => latest(accessor);
