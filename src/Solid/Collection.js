export const emptyKeySet = () => new Set();

export const applyChangesImpl = (setter, base, next, incoming, incomingKeys, applied, stale, conflict, getKeys) => () => {
  let result = applied;
  setter((state) => {
    if (base < state.revision) {
      result = stale;
      return state;
    }
    if (base !== state.revision || next <= base) {
      result = conflict;
      return state;
    }
    const live = new Set(incomingKeys);
    for (const key of live) {
      if (state.retired.has(key)) {
        result = conflict;
        return state;
      }
    }
    const retired = new Set(state.retired);
    for (const key of getKeys(state.rows)) {
      if (!live.has(key)) retired.add(key);
    }
    result = applied;
    return { rows: incoming, revision: next, retired };
  });
  return result;
};

export const insertImpl = (setter, insertRow, either, left, right) => () => {
  let outcome;
  setter((state) => {
    let nextState = state;
    either((dup) => { outcome = left(dup); })((rows) => {
      outcome = right(undefined);
      nextState = { rows, revision: state.revision, retired: state.retired };
    })(insertRow(state.rows));
    return nextState;
  });
  return outcome;
};

export const updateCollectionImpl = (setter, change, getEntries) => () => {
  setter((state) => {
    const nextRows = change(state.rows);
    if (getEntries(nextRows) === getEntries(state.rows)) return state;
    return { rows: nextRows, revision: state.revision, retired: state.retired };
  });
};
