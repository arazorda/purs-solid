import { createComponent } from "solid-js";

export const serverRenderSetupImpl = (handler) => (event, App) =>
  handler(event)(() => createComponent(App, {}))().then((next) => (next === null ? undefined : () => next()));
