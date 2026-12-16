export const capture = (flags) => () => {
  const { locale, timeZone } = Intl.DateTimeFormat().resolvedOptions();
  return { now: new Date().toISOString(), locale, timeZone, seed: crypto.getRandomValues(new Int32Array(1))[0], flags };
};

export const valid = ({ now, locale, timeZone }) => {
  try {
    if (!timeZone || new Date(now).toISOString() !== now) return false;
    new Intl.DateTimeFormat(locale, { timeZone });
    return true;
  } catch {
    return false;
  }
};
