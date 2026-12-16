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

// SameValueZero, matching Set in validate (including NaN).
export const same = (a) => (b) => a === b || (a !== a && b !== b);

export const updateRowImpl = (key, makePatch, rows) => {
  for (let i = 0; i < rows.length; i += 1) {
    const row = rows[i];
    if (row.key === key || (row.key !== row.key && key !== key)) {
      const next = rows.slice();
      next[i] = { key: row.key, value: { ...row.value, ...makePatch(row.value) } };
      return next;
    }
  }
  return rows;
};
