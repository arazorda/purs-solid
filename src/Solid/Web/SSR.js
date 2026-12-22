import { renderToStream, renderToString } from "@solidjs/web";

export { generateHydrationScript as hydrationScriptImpl } from "@solidjs/web";

const toSolid = ({ onError, ...options }) => ({ ...options, onError: onError && ((error) => { onError(error)(); }) });

export const renderToStringImpl = (options, view) => {
  let head = "";
  const html = renderToString(view, { ...toSolid(options), onHead: (tags) => { head = tags; } });
  return { html, head };
};

// The stream is a thenable of the finished page.
export const renderToStringAsyncImpl = async (options, view) => renderToStream(view, toSolid(options));

export const renderToReadableStreamImpl = (options, view) => renderToStream(view, toSolid(options)).readable;
