import {
  $PROXY,
  getOwner,
  isDisposed,
  affects as solidAffects,
  createOptimisticStore as solidCreateOptimisticStore,
  createProjection as solidCreateProjection,
  createStore as solidCreateStore,
  deep as solidDeep,
  isWrappable as solidIsWrappable,
  reconcile as solidReconcile,
  snapshot as solidSnapshot,
} from "solid-js";

const runPreparer = (prepare, value) => (prepare !== null ? prepare(value) : value);

const isProxy = (node) =>
  node !== null && typeof node === "object" && node[$PROXY] !== undefined;

const plain = (node) => (isProxy(node) ? solidSnapshot(node) : node);

export const createStoreImpl = (prepare, initial) => {
  const [store, setter] = solidCreateStore(runPreparer(prepare, initial));
  return { store: () => store, setter };
};

export const focusImpl = (keys) => (cursor) => {
  if (keys.length === 0) return cursor;
  return () => {
    let node = cursor();
    for (const k of keys) node = node[k];
    return node;
  };
};

// Solid 2.0.5's deep() tracks plain records through a separate node that
// affects() doesn't mark. A presence read subscribes to the record's mark
// without enumerating its keys or colliding with a user field.
const pendingKey = Symbol("purs-solid.pending");

export const valueImpl = (cursor) => () => {
  const node = cursor();
  if (!isProxy(node)) return node;
  Reflect.has(node, pendingKey);
  return solidDeep(node);
};

export const readyImpl = (cursor) => () => {
  const node = cursor();
  if (isProxy(node)) Reflect.has(node, pendingKey);
  return true;
};

const itemCursors = new WeakMap();

const itemCursor = (element) => {
  let cursor = itemCursors.get(element);
  if (cursor === undefined) {
    cursor = () => element;
    itemCursors.set(element, cursor);
  }
  return cursor;
};

export const itemsImpl = (cursor) => () => {
  const array = cursor();
  const out = new Array(array.length);
  for (let i = 0; i < array.length; i += 1) out[i] = itemCursor(array[i]);
  return out;
};

export const snapshot = (cursor) => () => plain(cursor());

const replaceContents = (draft, next) => {
  if (Array.isArray(draft)) {
    draft.length = next.length;
    for (let i = 0; i < next.length; i += 1) draft[i] = next[i];
    return;
  }
  for (const k of Object.keys(draft)) {
    if (!Object.prototype.hasOwnProperty.call(next, k)) delete draft[k];
  }
  for (const k of Object.keys(next)) draft[k] = next[k];
};

const rootRef = (draft) => ({
  get: () => draft,
  set: (next) => replaceContents(draft, next),
});

const childRef = (parent, k) => ({
  get: () => parent.get()[k],
  set: (next) => {
    parent.get()[k] = next;
  },
});

export const appendUpdate = (first) => (second) => (ref) => {
  first(ref);
  second(ref);
};

export const emptyUpdate = () => {};

export const updateImpl = (setter, change) => {
  setter((draft) => {
    change(rootRef(draft));
  });
};

export const atImpl = (keys) => (change) => (ref) => {
  let target = ref;
  for (const k of keys) target = childRef(target, k);
  change(target);
};

export const setImpl = (prepare) => (next) => (ref) => {
  ref.set(runPreparer(prepare, next));
};

export const modifyImpl = (prepare) => (f) => (ref) => {
  const next = f(plain(ref.get()));
  ref.set(runPreparer(prepare, next));
};

export const pushImpl = (prepare) => (element) => (ref) => {
  ref.get().push(runPreparer(prepare, element));
};

// Predicates see draft proxies; atomic fields are raw, so matching works.
export const filter = (keep) => (ref) => {
  const array = ref.get();
  let write = 0;
  for (let i = 0; i < array.length; i += 1) {
    if (keep(array[i])) {
      if (write !== i) array[write] = array[i];
      write += 1;
    }
  }
  if (write !== array.length) array.length = write;
};

export const atIndex = (index) => (change) => (ref) => {
  const array = ref.get();
  if (index >= 0 && index < array.length) change(childRef(ref, index));
};

export const each = (change) => (ref) => {
  const array = ref.get();
  for (let i = 0; i < array.length; i += 1) change(childRef(ref, i));
};

export const eachWhere = (predicate) => (change) => (ref) => {
  const array = ref.get();
  for (let i = 0; i < array.length; i += 1) {
    if (predicate(array[i])) change(childRef(ref, i));
  }
};

const reconcileWith = (prepare, next, key) => (ref) => {
  const prepared = runPreparer(prepare, next);
  if (ref.returnReconciled) {
    ref.returnReconciled(prepared);
    return;
  }
  const current = ref.get();
  if (isProxy(current) && solidIsWrappable(prepared)) solidReconcile(prepared, key)(current);
  else ref.set(prepared);
};

export const reconcileByPositionImpl = (prepare) => (next) => reconcileWith(prepare, next, null);

export const reconcileByImpl = (prepare) => (project) => (rows) => {
  const next = rows.map(({ value }) => value);
  // Guard arrays and primitives so a key field named "length" never inspects the root array.
  return reconcileWith(prepare, next, (item) =>
    Array.isArray(item) || item == null || typeof item !== "object" ? undefined : project(item)
  );
};

const lifetime = () => {
  const owner = getOwner();
  return () => {
    if (owner && isDisposed(owner)) throw new Error("purs-solid: projection used after disposal");
  };
};

export const createProjectionImpl = (prepare, compute, seed) => {
  const store = solidCreateProjection((draft) => {
    compute()(rootRef(draft));
  }, runPreparer(prepare, seed));
  const check = lifetime();
  return () => { check(); return store; };
};

const encodeSelectorKey = (k) => (typeof k === "string" ? "s:" + k : "n:" + k);

export const createSelectorImpl = (toKey, source) => {
  const check = lifetime();
  let previous;
  const selected = solidCreateProjection((draft) => {
    const next = encodeSelectorKey(toKey(source()));
    if (previous !== undefined && previous !== next) delete draft[previous];
    draft[next] = true;
    previous = next;
  }, {});
  return (candidate) => {
    const key = encodeSelectorKey(toKey(candidate));
    return () => { check(); return selected[key] === true; };
  };
};

export const createOptimisticStoreImpl = (prepare, initial) => {
  const [store, setter] = solidCreateOptimisticStore(runPreparer(prepare, initial));
  return { store: () => store, setter };
};

export const createOptimisticProjectionImpl = (prepare, compute, seed) => {
  const [store, setter] = solidCreateOptimisticStore((draft) => {
    compute()(rootRef(draft));
  }, runPreparer(prepare, seed));
  const check = lifetime();
  return { store: () => { check(); return store; }, setter: (f) => { check(); setter(f); } };
};

export const updateOptimisticImpl = updateImpl;

export const affectsImpl = (cursor) => {
  solidAffects(cursor());
};

export const createDerivedStoreImpl = (prepare, compute, seed) => {
  const [store, setter] = solidCreateStore((draft) => {
    compute()(rootRef(draft));
  }, runPreparer(prepare, seed));
  const check = lifetime();
  return { store: () => { check(); return store; }, setter: (f) => { check(); setter(f); } };
};

// Returning a root replacement/reconcile value lets Solid 2.0 reconcile it
// natively without reading the unresolved draft after `await`.
const applyAsyncRoot = (draft, change) => {
  let returned;
  change({
    get: () => draft,
    set: (next) => { returned = next; },
    returnReconciled: (next) => { returned = next; },
  });
  return returned;
};

// The derive function resolves after the Aff's update is applied to the draft.
export const createProjectionAsyncImpl = (affPromise, prepare, compute, seed) => {
  const store = solidCreateProjection(
    (draft) => affPromise(compute(), (change) => applyAsyncRoot(draft, change)),
    runPreparer(prepare, seed)
  );
  const check = lifetime();
  return { store: () => { check(); return store; }, refresh: { check, target: store, read: plain } };
};

export const createOptimisticProjectionAsyncImpl = (affPromise, prepare, compute, seed) => {
  const [store, setter] = solidCreateOptimisticStore(
    (draft) => affPromise(compute(), (change) => applyAsyncRoot(draft, change)),
    runPreparer(prepare, seed)
  );
  const check = lifetime();
  return {
    store: () => { check(); return store; },
    setter: (f) => { check(); setter(f); },
    refresh: { check, target: store, read: plain },
  };
};
