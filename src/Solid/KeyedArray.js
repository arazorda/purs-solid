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
export const applyPatch = (patch) => (value) => ({ ...value, ...patch });
