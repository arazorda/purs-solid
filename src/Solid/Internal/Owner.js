import { getOwner, isDisposed, runWithOwner } from "solid-js";

export const runWithOwnerImpl = (owner, setup) =>
  isDisposed(owner) ? null : runWithOwner(owner, () => ({ value: setup() }));

export const getOwnerImpl = () => {
  const owner = getOwner();
  if (owner == null) throw new Error("purs-solid: Setup code ran without an owner");
  return owner;
};
