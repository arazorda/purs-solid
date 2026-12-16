import { httpHeader, redirect, reload, respond } from "@solidjs/web";

export { httpStatus as httpStatusImpl, httpStatus as httpStatusTextImpl } from "@solidjs/web";

export const httpHeaderImpl = (name, value, append) => httpHeader(name, value, append ? { append: true } : undefined);

const safeRedirectUrl = (value) => {
  if (!value || value.trim() !== value || /[\u0000-\u001f\u007f-\u009f\\]/.test(value) || value.startsWith("//")) return false;
  if (/^[a-z][a-z\d+.-]*:/i.test(value) && !/^https?:\/\/[^/]/i.test(value)) return false;
  if (/^https?:\/\/[^/?#]*@/i.test(value)) return false;
  try {
    const url = new URL(value, "https://example.invalid/");
    return ["https:", "http:"].includes(url.protocol) && !url.username && !url.password;
  } catch {
    return false;
  }
};

// @solidjs/web joins `revalidate` with `,` and @solidjs/router splits on `,`.
// Degrade any key containing a comma to its prefix so JSON payloads never split.
const safeRevalidateOptions = (options) => {
  if (!Array.isArray(options?.revalidate)) return options;
  const sanitized = options.revalidate.map((key) => {
    if (typeof key !== "string" || !key.includes(",")) return key;
    const bracket = key.indexOf("[");
    return bracket >= 0 ? key.slice(0, bracket + 1) : key.split(",")[0];
  });
  return { ...options, revalidate: sanitized };
};

export const redirectImpl = (url) => (options) => {
  if (!safeRedirectUrl(url)) throw new Error("purs-solid: unsafe redirect URL");
  return redirect(url, safeRevalidateOptions(options));
};

export const reloadImpl = (options) => reload(safeRevalidateOptions(options));

export const respondImpl = (value) => (options) => respond(value, safeRevalidateOptions(options));
