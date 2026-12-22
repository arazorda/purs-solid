import { createRequestEvent, renderToString } from "@solidjs/web";
import { provideRequestEvent } from "@solidjs/web/storage";

// Runs the effect in a request and reports the response it left behind.
export const inRequestImpl = async (cookie, run) => {
  const event = createRequestEvent(new Request("https://app.test/", { headers: { cookie } }));
  const result = await provideRequestEvent(event, run);
  const { status, headers } = event.response;
  return { result, status: status ?? 200, trace: headers.get("x-trace") ?? "", cookies: headers.getSetCookie() };
};

export const runMiddleware = (middleware) => async () => {
  const event = createRequestEvent(new Request("https://app.test/old"));
  const response = await provideRequestEvent(event, () =>
    middleware(event, async () => new Response(`page ${new URL(event.request.url).pathname}`))
  );
  return `${await response.text()} ${response.headers.get("x-trace")}`;
};

export const runServerRenderSetup = (setupFn) => (appView) => async () => {
  const event = createRequestEvent(new Request("https://app.test/"));
  const App = () => appView();
  const next = await provideRequestEvent(event, () => setupFn(event, App));
  const Root = next || App;
  return provideRequestEvent(event, () => renderToString(() => Root({}), { noScripts: true }));
};

export const rawResponseFn = (status) => (body) => async () =>
  body === null
    ? new Response(null, { status, headers: status >= 300 && status < 400 ? { location: "/r" } : {} })
    : new Response(body, { status, headers: { "content-type": "application/json" } });

export const newRequest = (url) => () => new Request(url);

export const setHeader = (name) => (value) => (response) => () => response.headers.set(name, value);

// How the browser calls a server function: with whatever JSON it likes.
export const rawCall = (fn) => (argument) => async () => {
  try {
    return JSON.stringify(await fn(JSON.parse(argument)));
  } catch (error) {
    return `error: ${error.message}`;
  }
};

export const replyInfo = (reply) => {
  const { headers, status, value } = reply;
  return {
    status,
    location: headers.get("location") ?? "",
    revalidate: headers.get("x-revalidate") ?? "",
    custom: headers.get("x-custom") ?? "",
    value: JSON.stringify(value ?? null),
  };
};
