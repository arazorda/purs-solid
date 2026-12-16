const reserved = new Set(["annotation-xml", "color-profile", "font-face", "font-face-src", "font-face-uri", "font-face-format", "font-face-name", "missing-glyph"]);
export const validTag = (name) => /^[a-z][a-z0-9]*-[a-z0-9-]+$/.test(name) && !reserved.has(name);
export const detail = (event) => event.detail ?? null;
