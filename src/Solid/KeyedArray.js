export const validate = (duplicate, success, project, values) => {
  const seen = new Set();
  const rows = [];
  for (const value of values) {
    const key = project(value);
    if (seen.has(key)) return duplicate(key);
    seen.add(key);
    rows.push({ key, value });
  }
  return success(rows);
};
