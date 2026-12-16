import sanitizeHtml from "sanitize-html";

export const sanitize = (source) => sanitizeHtml(source, {
  allowedTags: ["p", "br", "b", "strong", "em", "i", "code", "pre", "blockquote", "ul", "ol", "li", "a"],
  allowedAttributes: { a: ["href", "title", "rel"] },
  allowedSchemes: ["http", "https", "mailto"],
  allowProtocolRelative: false,
  transformTags: {
    a: (tagName, attribs) => {
      const next = { ...attribs };
      if (next.href && /^https?:\/\/[^/?#]*@/i.test(next.href)) delete next.href;
      if (next.href && /^https?:/i.test(next.href)) next.rel = "noopener noreferrer";
      return { tagName, attribs: next };
    },
  },
});
