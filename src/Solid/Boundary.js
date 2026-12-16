export const readImpl = (key) => () => window.localStorage.getItem(key);
export const writeImpl = (key) => (value) => () => window.localStorage.setItem(key, value);
