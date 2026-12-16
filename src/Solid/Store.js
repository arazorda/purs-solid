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

const runPreparer = (prepare, value) => {
  if (prepare !== null) prepare(value);
};

const isProxy = (node) =>
  node !== null && typeof node === "object" && node[$PROXY] !== undefined;

const plain = (node) => (isProxy(node) ? solidSnapshot(node) : node);

export const createStoreImpl = (prepare, initial) => {
  runPreparer(prepare, initial);
  const [store, setter] = solidCreateStore(initial);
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
    if (!(k in next)) delete draft[k];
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
  runPreparer(prepare, next);
  ref.set(next);
};

export const modifyImpl = (prepare) => (f) => (ref) => {
  const next = f(plain(ref.get()));
  runPreparer(prepare, next);
  ref.set(next);
};

export const pushImpl = (prepare) => (element) => (ref) => {
  runPreparer(prepare, element);
  ref.get().push(element);
};

// Predicates see draft proxies; atomic fields are raw, so matching works.
export const filter = (keep) => (ref) => {
  const array = ref.get();
  for (let i = array.length - 1; i >= 0; i -= 1) {
    if (!keep(array[i])) array.splice(i, 1);
  }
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
  runPreparer(prepare, next);
  const current = ref.get();
  if (isProxy(current) && solidIsWrappable(next)) solidReconcile(next, key)(current);
  else ref.set(next);
};

export const reconcileByPositionImpl = (prepare) => (next) => reconcileWith(prepare, next, null);

export const reconcileByImpl = (prepare) => (project) => (rows) => {
  const keys = new Map();
  const next = rows.map(({ key, value }) => {
    keys.set(value, key);
    return value;
  });
  // Solid also asks for keys of proxies already present in the store.
  return reconcileWith(prepare, next, (item) => keys.has(item) ? keys.get(item) : project(item));
};

const lifetime = () => {
  const owner = getOwner();
  return () => {
    if (owner && isDisposed(owner)) throw new Error("purs-solid: projection used after disposal");
  };
};

export const createProjectionImpl = (prepare, compute, seed) => {
  runPreparer(prepare, seed);
  const store = solidCreateProjection((draft) => {
    compute()(rootRef(draft));
  }, seed);
  const check = lifetime();
  return () => { check(); return store; };
};

export const createSelectorImpl = (toKey, source) => {
  let previous;
  const selected = solidCreateProjection((draft) => {
    const next = toKey(source());
    if (previous !== undefined && previous !== next) delete draft[previous];
    draft[next] = true;
    previous = next;
  }, {});
  return (candidate) => {
    const key = toKey(candidate);
    return () => selected[key] === true;
  };
};

export const createOptimisticStoreImpl = (prepare, initial) => {
  runPreparer(prepare, initial);
  const [store, setter] = solidCreateOptimisticStore(initial);
  return { store: () => store, setter };
};

export const createOptimisticProjectionImpl = (prepare, compute, seed) => {
  runPreparer(prepare, seed);
  const [store, setter] = solidCreateOptimisticStore((draft) => {
    compute()(rootRef(draft));
  }, seed);
  const check = lifetime();
  return { store: () => { check(); return store; }, setter: (f) => { check(); setter(f); } };
};

export const updateOptimisticImpl = updateImpl;

export const affectsImpl = (cursor) => {
  solidAffects(cursor());
};

export const createDerivedStoreImpl = (prepare, compute, seed) => {
  runPreparer(prepare, seed);
  const [store, setter] = solidCreateStore((draft) => {
    compute()(rootRef(draft));
  }, seed);
  const check = lifetime();
  return { store: () => { check(); return store; }, setter: (f) => { check(); setter(f); } };
};

// The derive function resolves after the Aff's update is applied to the draft.
export const createProjectionAsyncImpl = (affPromise, prepare, compute, seed) => {
  runPreparer(prepare, seed);
  const store = solidCreateProjection(
    (draft) =>
      affPromise(compute(), (change) => {
        change(rootRef(draft));
      }),
    seed
  );
  const check = lifetime();
  return { store: () => { check(); return store; }, refresh: { check, target: store, read: plain } };
};
