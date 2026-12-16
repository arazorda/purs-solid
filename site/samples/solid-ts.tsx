// Idiomatic Solid 2 + TypeScript examples that pass `tsc --strict` cleanly,
// yet fail or misbehave at runtime. Extracted into the docs site by site/build.mjs.

// region ts-phases
function Counter() {
  const [count, setCount] = createSignal(0);

  // Compiles in TS: writes during component setup
  setCount(1);

  // Compiles in TS: effect writes back to its own input (feedback loop)
  createEffect(() => count(), (n) => setCount(n + 1));

  // Compiles in TS: writes reactive state inside cleanup
  onCleanup(() => setCount(0));

  return <button onClick={() => setCount((n) => n + 1)}>{count()}</button>;
}
// endregion

// region ts-ownership
let leakedMemo!: () => number;

createRoot((dispose) => {
  const [n] = createSignal(1);
  const doubled = createMemo(() => n() * 2);
  // Compiles in TS: handle escapes its owner and outlives dispose()
  leakedMemo = doubled;
  dispose();
});

// Reads a disposed memo later with no compiler warning
console.log(leakedMemo());
// endregion

// region ts-tasks
function Profile({ id }: { id: () => number }) {
  const [name, setName] = createSignal("");

  const reload = async () => {
    const res = await fetch(`/api/users/${id()}`);
    const data = await res.json();
    // Compiles in TS: slower response can overwrite newer click,
    // or fire after the component unmounts
    setName(data.name);
  };

  return <button onClick={reload}>{name()}</button>;
}
// endregion

// region ts-async
function UserCard({ id }: { id: () => number }) {
  const user = createMemo(async () => {
    const res = await fetch(`/api/users/${id()}`);
    // Compiles in TS: reactive read after `await` silently stops tracking
    const label = activeTab();
    return { ...(await res.json()), label };
  });

  // Compiles in TS: reading an async memo without a <Loading> boundary
  // suspends implicitly or throws if uncaught
  return <h1>{user().name}</h1>;
}
// endregion

// region ts-router
function Greeting({ id }: { id: () => number }) {
  // Compiles in TS: throws at runtime if rendered outside <Router>
  const navigate = useNavigate();
  const [search] = useSearchParams();

  // Compiles in TS: typo in path or wrong param type fails only at runtime
  return (
    <a href={`/user/${id()}?tab=${search.tba ?? "profile"}`} onClick={() => navigate("/home")}>
      Profile
    </a>
  );
}
// endregion

// region ts-server-rw
"use server";
import { query } from "@solidjs/router";

// Compiles in TS: nothing stops a cached query from running a DB write
export const getUser = query(async (id: number) => {
  await db.execute("UPDATE users SET views = views + 1 WHERE id = $1", [id]);
  return db.findUser(id);
}, "user");
// endregion

// region ts-revisions
async function saveProfile(orderId: number, draftName: string) {
  // Compiles in TS: OrderId and UserId are both `number`
  // Compiles in TS: no revision check (silently overwrites concurrent edits)
  // Compiles in TS: nothing stops patching `id` or nonexistent fields
  await renameUser({ id: orderId, name: draftName });
}
// endregion

// region ts-mutations
function IssueTicket({ name }: { name: () => string }) {
  const [error, setError] = createSignal<Error>();
  const submit = () => issueTicket(name()).catch(setError);

  // Compiles in TS: easy to omit pending/success states,
  // retry a non-idempotent write, or resend edited input on retry
  return (
    <Show when={error()}>
      <button onClick={submit}>Try again</button>
    </Show>
  );
}
// endregion

// region ts-collections
function TodoList({ rows }: { rows: () => Array<{ id: number; title: string }> }) {
  const [store, setStore] = createStore({ rows: rows() });

  // Compiles in TS: duplicate IDs corrupt keyed reconciliation at runtime
  // Compiles in TS: nothing stops mutating `row.id` in a draft
  const patch = (next: Array<{ id: number; title: string }>) => {
    setStore("rows", reconcile(next, { key: "id" }));
  };

  return (
    <For each={store.rows} keyed={(row) => row.id}>
      {(row) => <li>{row().title}</li>}
    </For>
  );
}
// endregion

// region ts-dom
function ProfileBanner({ url, bio, value, onInput }: Props) {
  return (
    <div>
      {/* Compiles in TS: accepts "javascript:alert(1)" */}
      <a href={url}>Website</a>
      {/* Compiles in TS: unsanitized HTML + competing child */}
      <p innerHTML={bio}>Fallback</p>
      {/* Compiles in TS: conflicting value/onInput or invalid ARIA string */}
      <input value={value} onInput={onInput} aria-expanded="yes" />
    </div>
  );
}
// endregion

// region ts-codecs
interface Order { id: number; amount: number; note?: string | null }

function parseOrders(raw: string): Order[] {
  // Compiles in TS: trusts wire shape blindly; NaN serializes as null
  return JSON.parse(raw) as Order[];
}

// In middleware / server handler: event.locals is untyped
function readGreeter(event: RequestEvent): string {
  return event.locals.greter; // Typo compiles silently -> undefined at runtime
}
// endregion

// region ts-hydration
function Banner({ flags }: { flags: Record<string, boolean> }) {
  // Compiles in TS: crashes on server or mismatches during hydration
  const width = window.innerWidth;
  const now = Date.now();
  // Compiles in TS: misspelled flag key silently evaluates to undefined
  const premium = flags["premuim"];

  return <h1 data-w={width}>{premium ? `Pro (${now})` : "Free"}</h1>;
}
// endregion

// region ts-unsafe
// Compiles in TS: any file in the app or a transitive dependency can bypass
// reactivity, inject raw HTML, or cast away types with no build-time audit
function Widget({ raw }: { raw: unknown }) {
  const snapshot = untrack(() => count());
  const html = (raw as any).markup;
  return <div innerHTML={html}>{snapshot}</div>;
}
// endregion
