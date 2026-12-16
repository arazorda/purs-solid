export const targetValueImpl = (event) => () => {
  const value = event.currentTarget?.value;
  return typeof value === "string" ? value : null;
};

export const targetCheckedImpl = (event) => () => {
  const checked = event.currentTarget?.checked;
  return typeof checked === "boolean" ? checked : null;
};
