import { isServer } from "@solidjs/web";

export const serverFunctionImpl = (run) => {
  if (!isServer) throw new Error("purs-solid: a server function is in the browser bundle. Re-export Solid.Start.UseServer from its module and build with purs-solid/vite.");
  return Object.assign((argument) => run(argument)(), { [Symbol.for("purs-solid/server-function")]: true });
};

export const callImpl = async (fn, argument) => fn(argument);
