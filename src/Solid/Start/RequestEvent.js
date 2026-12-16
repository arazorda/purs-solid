import { getRequestEvent, parseCookieHeader, serializeCookie } from "@solidjs/web";

export const getRequestEventImpl = () => getRequestEvent() ?? null;

export const request = (event) => event.request;

export const cookies = (event) => parseCookieHeader(event.request.headers.get("cookie"));

const responseHeaders = (event) => {
  const headers = event.response?.headers;
  if (headers == null) throw new Error("purs-solid: this request event has no response");
  return headers;
};

const checkCookieOption = (name, value) => {
  if (value !== undefined && /[;\r\n]/.test(value)) {
    throw new Error(`purs-solid: invalid cookie ${name}`);
  }
};

export const setCookieImpl = (event, name, value, options) => {
  checkCookieOption("path", options.path);
  checkCookieOption("domain", options.domain);
  const cookieOptions = { path: "/", httpOnly: true, secure: true, sameSite: "lax", ...options };
  responseHeaders(event).append("set-cookie", serializeCookie(name, value, cookieOptions));
};

export const deleteCookieImpl = (event, name, options) => {
  checkCookieOption("path", options.path);
  checkCookieOption("domain", options.domain);
  const cookieOptions = { path: "/", secure: true, ...options, maxAge: 0, expires: new Date(0) };
  responseHeaders(event).append("set-cookie", serializeCookie(name, "", cookieOptions));
};

export const setResponseStatusImpl = (event, status) => {
  if (event.response == null) throw new Error("purs-solid: this request event has no response");
  event.response.status = status;
};

export const responseHeaderImpl = (event, name, value, append) => {
  const headers = responseHeaders(event);
  if (append) headers.append(name, value);
  else headers.set(name, value);
};

export const localKeyImpl = (name) => Symbol(name);

export const getLocalImpl = (event, name) => event.locals[name] ?? null;

export const setLocalImpl = (event, name, value) => {
  event.locals[name] = { value };
};

// Store each registry entry directly under an enumerable symbol on event.locals
// so shallow copies stay isolated and survive Solid's request cloning.
const registryKey = (namespace, name) =>
  Symbol.for("purs-solid.request-local:" + JSON.stringify([namespace, name]));

export const readLocalImpl = (event, namespace, name) =>
  event.locals[registryKey(namespace, name)] ?? null;

export const writeLocalImpl = (event, namespace, name, value) => {
  event.locals[registryKey(namespace, name)] = { value };
};
