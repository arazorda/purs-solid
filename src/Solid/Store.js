import {
  $PROXY,
  createMemo,
  createOptimisticStore,
  createProjection,
  createStore,
  deep,
  markRaw,
  reconcile,
  refresh,
  snapshot as solidSnapshot,
} from "solid-js";

const isProxy = (node) => node?.[$PROXY] !== undefined;

const plain = (node) => (isProxy(node) ? solidSnapshot(node) : node);

// Solid tracks class instances per field too, which would hand PureScript code
// proxies of its data constructors. Marking a constructor keeps them as they are.
const prepare = (value) => {
  if (value === null || typeof value !== "object") return value;
  const prototype = Object.getPrototypeOf(value);
  if (prototype === Object.prototype || prototype === null || Array.isArray(value)) Object.values(value).forEach(prepare);
  else markRaw(prototype.constructor);
  return value;
};

const parts = ([store, setter], target = store) => ({
  store: () => store,
  setter,
  // Errors surface where the store is read.
  refresh: () => { refresh(target).catch(() => {}); },
});

export const createStoreImpl = (initial) => parts(createStore(prepare(initial)));

export const createOptimisticStoreImpl = (initial) => parts(createOptimisticStore(prepare(initial)));

export const createProjectionImpl = (options, source) => {
  const store = createProjection(() => prepare(source()), null, options);
  return () => store;
};

export const createAsyncStoreImpl = ({ onClient, options }, run) => {
  const { ssr: { encode, decode } = onClient, deferStream, ...rest } = options;
  if (!decode) {
    return parts(createOptimisticStore(() => run(encode)().then(prepare), null, { ...rest, deferStream, ssrSource: "client" }));
  }
  const source = createMemo(() => run(encode)(), { name: rest.name, deferStream, ssrSource: "server" });
  return parts(createOptimisticStore(() => prepare(decode(source())()), null, rest), source);
};

// A store is a function returning its node, like an `Accessor`.
export const focusImpl = (label) => (store) => () => store()[label];

export const valueImpl = (store) => () => {
  const node = store();
  return isProxy(node) ? deep(node) : node;
};

const cursors = new WeakMap();

const cursor = (element) => {
  if (!cursors.has(element)) cursors.set(element, () => element);
  return cursors.get(element);
};

export const itemsImpl = (store) => () => store().map(cursor);

export const snapshot = (store) => () => plain(store());

// An update gets a reference to the part of the draft it changes.
const field = (parent, key) => ({
  get: () => parent.get()[key],
  set: (next) => { parent.get()[key] = next; },
});

export const updateImpl = (setter, update) => {
  setter((draft) => {
    update({ get: () => draft, set: (next) => { Object.assign(draft, next); } });
  });
};

export const appendUpdate = (first) => (second) => (ref) => {
  first(ref);
  second(ref);
};

export const memptyUpdate = () => {};

export const atImpl = (label) => (update) => (ref) => update(field(ref, label));

export const atIndex = (index) => (update) => (ref) => {
  const array = ref.get();
  if (index >= 0 && index < array.length) update(field(ref, index));
};

export const modify = (f) => (ref) => ref.set(prepare(f(plain(ref.get()))));

export const push = (element) => (ref) => {
  ref.get().push(prepare(element));
};

export const unshift = (element) => (ref) => {
  ref.get().unshift(prepare(element));
};

export const insertAt = (index) => (element) => (ref) => {
  const array = ref.get();
  if (index >= 0 && index <= array.length) array.splice(index, 0, prepare(element));
};

export const removeAt = (index) => (ref) => {
  const array = ref.get();
  if (index >= 0 && index < array.length) array.splice(index, 1);
};

export const swap = (i) => (j) => (ref) => {
  const array = ref.get();
  if (i >= 0 && i < array.length && j >= 0 && j < array.length && i !== j) {
    const tmp = array[i];
    array[i] = array[j];
    array[j] = tmp;
  }
};

export const filter = (keep) => (ref) => {
  const array = ref.get();
  const kept = array.filter(keep);
  kept.forEach((element, i) => {
    if (array[i] !== element) array[i] = element;
  });
  array.length = kept.length;
};

export const each = (update) => (ref) => {
  const array = ref.get();
  for (let i = 0; i < array.length; i += 1) update(field(ref, i));
};

export const eachWhere = (matches) => (update) => (ref) => {
  ref.get().forEach((element, i) => {
    if (matches(element)) update(field(ref, i));
  });
};

export const reconcileImpl = (key) => (next) => (ref) => {
  reconcile(prepare(next), key)(ref.get());
};

export const reconcileRecord = (next) => (ref) => {
  reconcile(prepare(next), null)(ref.get());
};

export const createSelectorImpl = (toKey, source) => {
  // The prefix keeps keys such as "__proto__" ordinary.
  const selected = createProjection(() => ({ [`key:${toKey(source())}`]: true }));
  return (key) => () => selected[`key:${toKey(key)}`] === true;
};
