import { HydrationScript, configureServerErrors, renderToStream, renderToString } from "@solidjs/web";
import { createComponent } from "solid-js";

export { generateHydrationScript as hydrationScriptImpl } from "@solidjs/web";

export const hydrationScriptElementImpl = (options) => () => createComponent(HydrationScript, options);

const toError = (error) => (error instanceof Error ? error : new Error(String(error)));

export const configureServerErrorsImpl = (onError) => {
  configureServerErrors({ onError: onError ? (error) => { onError(toError(error))(); } : undefined });
};

const toSolid = ({ onError, onHead, ...options }) => ({
  ...options,
  onError: onError && ((error) => { onError(toError(error))(); }),
  onHead: onHead && ((tags) => { onHead(tags)(); }),
});

export const renderToStringImpl = (options, view) => {
  let head = "";
  const solid = toSolid(options);
  const html = renderToString(view, {
    ...solid,
    onHead: (tags) => {
      head = tags;
      solid.onHead?.(tags);
    },
  });
  return { html, head };
};

// The stream is a thenable of the finished page.
export const renderToStringAsyncImpl = async (options, view) => renderToStream(view, toSolid(options));

export const renderToStringAsyncWithHeadImpl = async (options, view) => {
  let head = "";
  const solid = toSolid(options);
  const html = await renderToStream(view, {
    ...solid,
    onHead: (tags) => {
      head = tags;
      solid.onHead?.(tags);
    },
  });
  return { html, head };
};

export const renderToReadableStreamImpl = (options, view) => renderToStream(view, toSolid(options)).readable;
