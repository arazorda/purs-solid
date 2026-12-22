import { createComponent, untrack } from "solid-js";

// Modes: 0 = plain, 1 = getter (Accessor/JSX), 2 = Array JSX, 3 = Effect Unit, 4 = a -> Effect Unit.
export const jsField = (mode, name, value) => {
  if (mode === 1) return [name, { get: value, enumerable: true }];
  if (mode === 2) return [name, { get: () => value.map((item) => item()), enumerable: true }];
  if (mode === 3) return [name, { value: () => value(), enumerable: true }];
  if (mode === 4) return [name, { value: (arg) => value(arg)(), enumerable: true }];
  return [name, { value, enumerable: true }];
};

export const jsElementImpl = (component, fields) => () =>
  createComponent(component, Object.defineProperties({}, Object.fromEntries(fields)));

// Reader modes for incoming JS/TSX props -> PureScript Record:
// 0 = plain, 1 = Accessor/JSX, 2 = Array JSX, 3 = Effect Unit, 4 = a -> Effect Unit,
// 5 = Maybe a, 6 = Accessor (Maybe a), 7 = Maybe (Effect Unit), 8 = Maybe (a -> Effect Unit).
export const jsReader = (mode, name, toMaybe) => (props, target) => {
  if (mode === 1) {
    target[name] = () => props[name];
  } else if (mode === 2) {
    const raw = untrack(() => props[name]);
    target[name] = Array.isArray(raw) ? raw.map((item) => () => item) : raw == null ? [] : [() => raw];
  } else if (mode === 3) {
    target[name] = () => { props[name](); };
  } else if (mode === 4) {
    target[name] = (arg) => () => { props[name](arg); };
  } else if (mode === 5) {
    target[name] = toMaybe(props[name] ?? null);
  } else if (mode === 6) {
    target[name] = () => toMaybe(props[name] ?? null);
  } else if (mode === 7) {
    const fn = props[name];
    target[name] = toMaybe(fn == null ? null : () => { fn(); });
  } else if (mode === 8) {
    const fn = props[name];
    target[name] = toMaybe(fn == null ? null : (arg) => () => { fn(arg); });
  } else {
    target[name] = props[name];
  }
};

export const toJsComponentImpl = (readers, render) => (props) => {
  const converted = {};
  for (const read of readers) read(props, converted);
  return render(converted)();
};
