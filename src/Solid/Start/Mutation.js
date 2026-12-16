export const freshKey = () => crypto.randomUUID();

// Separate table per endpoint. Never evict a pending request, even if it
// runs longer than the retention window. Fail closed on capacity pressure.
export const deduplicate = (prepare) => {
  const requests = new Map();
  return Object.assign(async (raw) => {
    const { scope, key, input, execute } = await prepare(raw)();
    if (!scope || !/^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(key))
      throw new Error("Invalid mutation scope or key");
    const id = JSON.stringify([scope, key]);
    const body = JSON.stringify(input);
    const now = Date.now();
    for (const [name, entry] of requests) if (entry.expires <= now) requests.delete(name);
    const prior = requests.get(id);
    if (prior) {
      if (prior.body !== body) throw new Error("Mutation key reused with different input");
      if (prior.promise) return prior.promise;
    } else if (requests.size >= 4096) throw new Error("Mutation replay table full");
    const entry = { body, expires: Infinity };
    requests.set(id, entry);
    entry.promise = Promise.resolve().then(execute).catch((error) => {
      entry.promise = null;
      throw error;
    }).finally(() => { entry.expires = Date.now() + 300000; });
    return entry.promise;
  }, { [Symbol.for("purs-solid/server-function")]: true });
};
