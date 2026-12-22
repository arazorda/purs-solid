import sanitizeHtml from "sanitize-html";

const blockedTags = new Set(["script", "style", "iframe", "object", "embed", "base", "meta", "link"]);
const blockedSchemes = new Set(["javascript", "vbscript", "data"]);

const cleanAttr = (attr) => typeof attr === "string" && attr.trim() !== "*" && !/^on/i.test(attr.trim());

const defaults = {
  allowedTags: ["p", "br", "b", "strong", "em", "i", "code", "pre", "blockquote", "ul", "ol", "li", "a"],
  allowedAttributes: { a: ["href", "title", "rel"] },
  allowedSchemes: ["http", "https", "mailto"],
  allowProtocolRelative: false,
  transformTags: {
    a: (tagName, attribs) => {
      const next = { ...attribs };
      if (typeof next.href === "string") {
        const trimmed = next.href.trim();
        const normalized = trimmed.replace(/[\0-\x20]/g, "");
        if (/^https?:\/\/[^/?#]*@/i.test(normalized)) delete next.href;
        else {
          next.href = trimmed;
          if (/^https?:/i.test(normalized)) next.rel = "noopener noreferrer";
        }
      }
      return { tagName, attribs: next };
    },
  },
};

export const sanitizeWithImpl = (options) => (source) => {
  const allowedTags = options.allowedTags
    ? options.allowedTags.filter((tag) => !blockedTags.has(String(tag).trim().toLowerCase()))
    : defaults.allowedTags;
  const allowedSchemes = options.allowedSchemes
    ? options.allowedSchemes.filter((scheme) => !blockedSchemes.has(String(scheme).replace(/[\0-\x20]/g, "").toLowerCase()))
    : defaults.allowedSchemes;
  let allowedAttributes = defaults.allowedAttributes;
  if (options.allowedAttributes) {
    allowedAttributes = {};
    for (const [tag, attrs] of Object.entries(options.allowedAttributes)) {
      if (Array.isArray(attrs)) allowedAttributes[tag] = attrs.filter(cleanAttr);
    }
    allowedAttributes.a = [...new Set([...(allowedAttributes.a ?? []), "rel"])];
  }
  return sanitizeHtml(source, {
    ...defaults,
    ...(options.allowedClasses ? { allowedClasses: options.allowedClasses } : {}),
    allowedTags,
    allowedSchemes,
    allowedAttributes,
    allowProtocolRelative: false,
    transformTags: defaults.transformTags,
  });
};
