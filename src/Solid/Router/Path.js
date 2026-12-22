export const routePattern = (path) => ({
  path,
  segments: path.split("/").filter(Boolean).map((text) => {
    const param = /^([:*])([^?]+)(\??)$/.exec(text);
    return param ? { name: param[2], rest: param[1] === "*", optional: param[3] === "?" } : { text };
  }),
});

export const hrefImpl = (toNullable, pattern, params) => {
  const parts = pattern.segments.flatMap(({ text, name, rest, optional }) => {
    if (text !== undefined) return text;
    const value = optional ? toNullable(params[name]) : params[name];
    if (value === null) return [];
    return (rest ? value.split("/") : [value]).map(encodeURIComponent);
  });
  return `/${parts.join("/")}`;
};
