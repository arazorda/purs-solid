export const freshKey = () => {
  if (typeof crypto.randomUUID === "function") return crypto.randomUUID();
  const bytes = crypto.getRandomValues(new Uint8Array(16));
  bytes[6] = (bytes[6] & 0x0f) | 0x40;
  bytes[8] = (bytes[8] & 0x3f) | 0x80;
  const hex = Array.from(bytes, (b) => b.toString(16).padStart(2, "0")).join("");
  return `${hex.slice(0, 8)}-${hex.slice(8, 12)}-${hex.slice(12, 16)}-${hex.slice(16, 20)}-${hex.slice(20)}`;
};

const canonical = (value) => {
  if (value === null || typeof value !== "object") return value;
  if (Array.isArray(value)) return value.map(canonical);
  const out = {};
  for (const key of Object.keys(value).sort()) out[key] = canonical(value[key]);
  return out;
};

// Separate table per endpoint. Never evict a pending request, even if it
// runs longer than the retention window. Fail closed on capacity pressure.
export const deduplicate = (prepare) => {
  const pending = new Map();
  const completed = new Map();
  return Object.assign(async (raw) => {
    const { scope, key, input, execute } = await prepare(raw)();
    if (!scope || !/^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(key))
      throw new Error("Invalid mutation scope or key");
    const id = JSON.stringify([scope, key.toLowerCase()]);
    const body = JSON.stringify(canonical(input));
    const now = Date.now();
    for (const [name, entry] of completed) {
      if (entry.expires > now) break;
      completed.delete(name);
    }
    const prior = pending.get(id) ?? completed.get(id);
    if (prior) {
      if (prior.body !== body) throw new Error("Mutation key reused with different input");
      if (prior.promise) return prior.promise;
      completed.delete(id);
    } else if (pending.size + completed.size >= 4096) {
      throw new Error("Mutation replay table full");
    }
    const entry = { body, expires: Infinity, promise: null };
    pending.set(id, entry);
    entry.promise = Promise.resolve().then(execute).catch((error) => {
      entry.promise = null;
      throw error;
    }).finally(() => {
      pending.delete(id);
      entry.expires = Date.now() + 300000;
      completed.delete(id);
      completed.set(id, entry);
    });
    return entry.promise;
  }, { [Symbol.for("purs-solid/server-function")]: true });
};
