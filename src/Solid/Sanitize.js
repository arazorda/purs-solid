import sanitizeHtml from "sanitize-html";

export const sanitize = (source) => sanitizeHtml(source, {
  allowedTags: ["p", "br", "b", "strong", "em", "i", "code", "pre", "blockquote", "ul", "ol", "li", "a"],
  allowedAttributes: { a: ["href", "title"] },
  allowedSchemes: ["http", "https", "mailto"],
  allowProtocolRelative: false,
});
