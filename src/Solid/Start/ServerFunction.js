import { isResponseEnvelope, isServer } from "@solidjs/web";

export const serverFunctionImpl = (run) => {
  if (!isServer) throw new Error("purs-solid: a server function is in the browser bundle. Re-export Solid.Start.UseServer from its module and build with purs-solid/vite.");
  return Object.assign((argument) => run(argument)(), { [Symbol.for("purs-solid/server-function")]: true });
};

export const callImpl = async (fn, argument) => fn(argument);

export const callReplyImpl = async (fn, argument) => {
  const result = await fn(argument);
  if (isResponseEnvelope(result)) return result.value === undefined ? null : { value: result.value };
  if (typeof Response !== "undefined" && result instanceof Response) {
    const isRedirect =
      result.headers.has("X-Server-Function-Redirect") ||
      (result.status >= 300 && result.status < 400 && result.status !== 304);
    if (isRedirect || !result.body) return null;
    const text = await result.text();
    return text === "" ? null : { value: JSON.parse(text) };
  }
  return result === undefined ? null : { value: result };
};
