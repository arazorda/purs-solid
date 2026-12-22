// A URL-encoded form arrives as `URLSearchParams`.
export const toFormData = (value) => {
  if (value instanceof FormData) return value;
  if (!(value instanceof URLSearchParams)) return null;
  const data = new FormData();
  for (const [name, field] of value) data.append(name, field);
  return data;
};
