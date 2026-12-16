import { untrack } from "solid-js";

export const untrackImpl = (accessor) => () => untrack(accessor);
