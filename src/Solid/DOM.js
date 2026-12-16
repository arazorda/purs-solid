const reserved = new Set(["annotation-xml", "color-profile", "font-face", "font-face-src", "font-face-uri", "font-face-format", "font-face-name", "missing-glyph"]);
export const validTag = (name) => /^[a-z][a-z0-9]*-[a-z0-9-]+$/.test(name) && !reserved.has(name);

const isPlainJson = (value, seen) => {
  if (value === null || typeof value === "boolean" || typeof value === "string") return true;
  if (typeof value === "number") return Number.isFinite(value);
  if (typeof value !== "object") return false;
  if (seen.has(value)) return false;
  seen.add(value);
  if (Array.isArray(value)) {
    for (let i = 0; i < value.length; i += 1) {
      if (!isPlainJson(value[i], seen)) return false;
    }
    return true;
  }
  const proto = Object.getPrototypeOf(value);
  if (proto !== Object.prototype && proto !== null) return false;
  for (const key of Object.keys(value)) {
    if (!isPlainJson(value[key], seen)) return false;
  }
  return true;
};

// Reject non-JSON objects (DOM nodes, Dates, functions, NaN, cycles) before
// handing event.detail to Codec.decode. Return undefined on invalid payloads so
// decoders reject them instead of mistaking class instances for plain objects.
export const detail = (event) => {
  const raw = event.detail === undefined ? null : event.detail;
  return isPlainJson(raw, new WeakSet()) ? raw : undefined;
};
