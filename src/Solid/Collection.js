// SameValueZero, like KeyedArray.validate. Never mutate the previous state.
export const reconcileKeys = (retired) => (before) => (after) => {
  const live = new Set(after);
  if (retired.some((key) => live.has(key))) return { reused: true, retired };
  return { reused: false, retired: retired.concat(before.filter((key) => !live.has(key))) };
};
