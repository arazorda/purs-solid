import sanitizeHtml from "sanitize-html";

export const sanitizeImpl = (html) =>
  sanitizeHtml(html, {
    allowedTags: ["p", "br", "b", "strong", "em", "i", "code", "pre", "blockquote", "ul", "ol", "li", "a"],
    allowedAttributes: { a: ["href", "rel"] },
    transformTags: { a: sanitizeHtml.simpleTransform("a", { rel: "noopener noreferrer" }) },
  });
