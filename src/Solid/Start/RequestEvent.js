import { getRequestEvent, parseCookieHeader, serializeCookie } from "@solidjs/web";

export const getRequestEventImpl = () => getRequestEvent() ?? null;

export const request = (event) => event.request;

export const cookies = (event) => parseCookieHeader(event.request.headers.get("cookie"));

export const convertExpires = (toEpochMs) => (options) =>
  "expires" in options ? { ...options, expires: new Date(toEpochMs(options.expires)) } : options;

export const setCookieImpl = (event, name, value, options) => {
  // Solid doesn't escape these two.
  if (/[;\x00-\x1f\x7f]/.test(`${options.path ?? ""}${options.domain ?? ""}`)) throw new Error("purs-solid: invalid cookie path or domain");
  const defaults = { path: "/", httpOnly: true, secure: true, sameSite: "lax" };
  event.response.headers.append("set-cookie", serializeCookie(name, value, { ...defaults, ...options }));
};

export const deleteCookieImpl = (event, name, options) => {
  const { expires: _, ...rest } = options;
  setCookieImpl(event, name, "", { ...rest, maxAge: 0 });
};

export const setResponseStatusImpl = (event, status) => {
  event.response.status = status;
};

export const setResponseHeaderImpl = (event, name, value) => {
  event.response.headers.set(name, value);
};

export const appendResponseHeaderImpl = (event, name, value) => {
  event.response.headers.append(name, value);
};

export const getNonceImpl = (event) => (typeof event.nonce === "string" ? event.nonce : null);

export const setNonceImpl = (event, nonce) => {
  event.nonce = nonce;
};

export const setRenderModeImpl = (event, mode) => {
  event.renderMode = mode;
};

export const localKey = (name) => Symbol(name);

export const getLocalImpl = (event, key) => event.locals[key] ?? null;

export const setLocalImpl = (event, key, slot) => {
  event.locals[key] = slot;
};
