import { createRoot, runWithOwner } from "solid-js";

export { createRoot as createRootImpl };

export const createDetachedRootImpl = (body, options) => runWithOwner(null, () => createRoot(body, options));
