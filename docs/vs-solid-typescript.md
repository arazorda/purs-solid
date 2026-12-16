# Solid 2 + TypeScript vs. purs-solid

`purs-solid` targets Solid 2's public API and compiled template model, while turning runtime conventions and dev-mode warnings into compile-time errors.

Every Solid 2 + TypeScript example below passes `tsc --strict` cleanly and fails or misbehaves at runtime. Every safe `purs-solid` counterpart is compiled in [site/src/Site/Samples/Comparisons.purs](../site/src/Site/Samples/Comparisons.purs), and the rejected PureScript expressions are verified by [test/types/run-types.mjs](../test/types/run-types.mjs).

## Overview

| Area | Solid 2 + TypeScript | purs-solid |
| --- | --- | --- |
| [1. Reactive phases](#1-reactive-phases-setup-effects-cleanup-and-feedback-loops) | Writes in setup, effects or cleanup compile silently | Separate `Setup`, `Managed`, `Settled`, `Sink`, `Cleanup`, `Event`, `Load`, `Read`, `Action` phases |
| [2. Scoped ownership & roots](#2-scoped-ownership-detached-roots-and-external-refs) | Memos, writers and root handles can escape their owner | Rank-2 regions (`Component.scoped`, `Root.withRoot`) and ref write checks |
| [3. Async event tasks](#3-owner-bound-async-event-tasks-and-concurrency-policies) | Overlapping handlers race and can write after unmount | Owner-bound `Event.createTask` (`Latest` / `Queue` / `Parallel`) and write-free `Event.sendDetached` |
| [4. Async readiness & tracking](#4-async-readiness-untracked-reads-after-await-and-loading-dependencies) | Implicit suspension; reads after `await` stop tracking silently | `Async a` must be awaited; inputs captured before `Load`; `loadingOn` rejects nested accessors |
| [5. Router & links](#5-route-scoped-hooks-typed-path-params-and-search-schemas) | Hooks throw outside `<Router>`; string URLs drift | Route hooks require `RouteSetup`; type-level path parsing and `SafeUrl` `href` |
| [6. Server reads vs. writes](#6-separating-server-reads-from-writes) | Cached `"use server"` queries can execute DB writes | `ServerQuery` runs in `Read` (no `MonadEffect`) and cannot mix with `ServerMutation` |
| [7. Snapshots & revisions](#7-revision-checked-entity-edits-and-phantom-ids) | `OrderId` and `UserId` are both `number`; stale updates clobber | `Read.snapshot` + `Mutation.edit` enforce phantom entity IDs, revisions and valid patch fields |
| [8. Mutation states & retry](#8-exhaustive-mutation-states-and-attempt-scoped-retries) | Easy to drop states, retry non-idempotent writes or resend changed inputs | `Mutation.view` requires all 4 states; attempt-scoped `retry` only on `Mutation.Retryable` |
| [9. Stores & keyed lists](#9-duplicate-checked-keyed-arrays-collections-and-versioned-stores) | Duplicate keys corrupt reconciliation; drafts can mutate IDs | `KeyedArray` validates uniqueness once; `Store.patch` forbids key edits; `versionedCollection` checks revisions |
| [10. DOM, URLs, HTML & ARIA](#10-safeurl-trustedhtml-non-conflicting-bindings-and-wai-aria) | Raw strings in `href`/`innerHTML`, conflicting props, bad ARIA strings | `SafeUrl`, `TrustedHtml` (`Solid.Sanitize`), non-conflicting `bindValue`, typed WAI-ARIA 1.2 |
| [11. Codecs & request locals](#11-shared-wire-codecs-finite-numbers-and-typed-request-registries) | `JSON.parse(...) as T`, `NaN -> null`, untyped `event.locals` | `Codec.derived` rejects raw `Number`/`Nullable`/`Json`; typed `Request.Registry` |
| [12. SSR, hydration & flags](#12-rendering-environments-hydration-snapshots-and-typed-feature-flags) | `window`, `Date.now()`, flag typos cause crashes or hydration drift | `Browser`/`Server`/`Universal` views, `Setup.onServer`, `Application` snapshots & flag schemas |
| [13. Escape hatches & CI audit](#13-isolated-escape-hatches-and-strict-ci-auditing) | `untrack()`, `innerHTML`, `as any` allowed in any file | Optional `purs-solid-unsafe` + `purs-solid check --strict` and SHA-256 `purs-solid.audit.json` |

---

## 1. Reactive phases: setup, effects, cleanup and feedback loops

### Solid 2 + TypeScript (compiles · fails at runtime)

```tsx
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
```

**Runtime failure:** Writing in setup causes extra mount work, writing an effect's own dependency creates a feedback loop, and writing in `onCleanup` mutates state during teardown. Solid 2 can only emit dev-mode warnings.

### Rejected by `purs-solid` at compile time

- `liftEffect (set setCount 1)` in `Setup` → `No type class instance was found for MonadEffect (SetupFor Universal)`
- `createEffect_ count (\_ -> modify_ setCount (_ + 1))` → `No type class instance was found for CanWrite Sink`
- `onCleanup (set setCount 0)` → `No type class instance was found for CanWrite Cleanup`
- `Scope.timeout 0 (set setCount 1)` in `Managed` → requires `Settled` (`onSettled`)

### Safe `purs-solid`

```purescript
counter :: Component.Component {}
counter = Component.scoped \_ -> do
  count /\ setCount <- createSignal 0
  doubled <- createMemo ((_ * 2) <$> count)
  -- Sink can update external state (like document.title), never signals
  observeMemo doubled (Scope.perform <<< Scope.setTitle <<< show)
  pure $ H.button
    { onClick: Event.handler \_ -> modify_ setCount (_ + 1) }
    (show <$> doubled)
```

---

## 2. Scoped ownership, detached roots and external refs

### Solid 2 + TypeScript (compiles · fails at runtime)

```tsx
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
```

**Runtime failure:** Escaped memos, writers or subscriptions outlive `dispose()`, silently returning stale values or leaking work across scopes.

### Rejected by `purs-solid` at compile time

- `Root.withRoot (Root.memo (pure 1))` → rigid type variable `s` escapes `Root.withRoot`
- `Scope.writeRef ref memo` → component memos cannot be stashed in an external ref
- `Event.handler (const otherOwnerWrite)` → rigid region mismatch (`EventFor s` vs owner `t`)

### Safe `purs-solid`

```purescript
detached :: Aff Int
detached = Root.withRoot do
  input /\ writer <- Root.signal 1
  doubled <- Root.memo ((_ * 2) <$> input)
  Root.write writer 3
  Root.flush
  -- Only plain values can leave the region; handles are tied to `s`
  Root.read doubled
```

---

## 3. Owner-bound async event tasks and concurrency policies

### Solid 2 + TypeScript (compiles · fails at runtime)

```tsx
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
```

**Runtime failure:** Overlapping clicks race in network completion order, and responses arriving after unmount write to a disposed component.

### Rejected by `purs-solid` at compile time

- `Event.send job (const (pure unit))` → requires an owner-scoped `Task` (`Event.latest` / `Event.createTask`)
- `Event.sendDetached (pure unit) (const (set setName "x"))` → `No type class instance was found for CanWrite Detached`
- `Event.send taskA (pure unit) (const ownerBWrite)` → rigid region mismatch across owners

### Safe `purs-solid`

```purescript
profile :: (Int -> Load String) -> Component.Component { id :: Accessor Int }
profile fetchName = Component.scoped \props -> do
  name <- Owned.signal ""
  -- Latest cancels superseded work and drops completions after unmount
  run <- Event.latest
  pure $ H.button
    { onClick: Event.handle props.id \id _ ->
        run (fetchName id) (either (\_ -> name.set "Error") name.set)
    }
    name.value
```

---

## 4. Async readiness, untracked reads after await and loading dependencies

### Solid 2 + TypeScript (compiles · fails at runtime)

```tsx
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
```

**Runtime failure:** Reading `user()` outside a `<Loading>` boundary suspends implicitly or throws, and reading `activeTab()` after `await` never subscribes to future changes.

### Rejected by `purs-solid` at compile time

- `H.h1 {} user` (where `user :: Async String`) → `Async String` cannot render directly without `Control.await`
- `createAsync (pure (Async.delay ms *> liftEffect (getCommitted tab)))` → `No type class instance was found for MonadEffect Load`
- `Control.loadingOn nestedAccessor empty empty` → rejects nested `Accessor`, nested `Async`, functions and opaque types

### Safe `purs-solid`

```purescript
userCard
  :: (Int -> String -> Load { name :: String })
  -> Accessor Int
  -> Accessor String
  -> Setup JSX
userCard fetchUser id activeTab = do
  -- Every reactive dependency is captured before the Load begins
  user /\ _ <- createAsync (fetchUser <$> id <*> activeTab)
  pure $ Control.await (H.p {} "Loading…") user \ready ->
    H.h1 {} (_.name <$> ready)
```

---

## 5. Route-scoped hooks, typed path params and search schemas

### Solid 2 + TypeScript (compiles · fails at runtime)

```tsx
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
```

**Runtime failure:** Router hooks throw if rendered outside `<Router>`; typos in route paths or query keys produce broken links or `undefined` silently.

### Rejected by `purs-solid` at compile time

- `Router.useNavigate` in plain `Setup` → missing `Routed` capability (requires `Router.RouteSetup`)
- `Query.useQuery getUser (pure 1)` in plain `Setup` → missing `Routed` capability
- `href @"/users/:id<int>" { id: "7" }` → `Could not match type String with type Int`

### Safe `purs-solid`

```purescript
userPage :: Router.Page (id :: Int)
userPage = Router.page \params -> do
  nav <- Router.useNavigate
  search <- useSearch @(tab :: Maybe String)
  let
    label { id } { tab } =
      "User " <> show id <> " · " <> fromMaybe "profile" tab
  pure $ H.a
    { href: href @"/users/:id<int>" { id: 7 }
    , onClick: Event.handler \_ -> Router.navigateTo @"/" nav {}
    }
    (label <$> params <*> searchParams search)
```

---

## 6. Separating server reads from writes

### Solid 2 + TypeScript (compiles · fails at runtime)

```tsx
"use server";
import { query } from "@solidjs/router";

// Compiles in TS: nothing stops a cached query from running a DB write
export const getUser = query(async (id: number) => {
  await db.execute("UPDATE users SET views = views + 1 WHERE id = $1", [id]);
  return db.findUser(id);
}, "user");
```

**Runtime failure:** Prefetching, SSR hydration or cache revalidation replays the query and mutates database state unexpectedly.

### Rejected by `purs-solid` at compile time

- `Server.serverQuery (\_ -> liftEffect dbWrite)` → `No type class instance was found for MonadEffect Read`
- `Query.queryServer saveUser` (where `saveUser :: ServerMutation ...`) → `WriteMode` cannot match `QueryMode`
- `Server.load saveUser` → only `ServerQuery` can be passed to `Server.load`

### Safe `purs-solid`

```purescript
-- ServerQuery runs in Read: no MonadEffect, cannot write to a DB
getUser :: Server.ServerQuery Int String
getUser = Server.serverQuery \id ->
  Read.getText ("https://api.example.com/users/" <> show id)
```

---

## 7. Revision-checked entity edits and phantom IDs

### Solid 2 + TypeScript (compiles · fails at runtime)

```tsx
async function saveProfile(orderId: number, draftName: string) {
  // Compiles in TS: OrderId and UserId are both `number`
  // Compiles in TS: no revision check (silently overwrites concurrent edits)
  // Compiles in TS: nothing stops patching `id` or nonexistent fields
  await renameUser({ id: orderId, name: draftName });
}
```

**Runtime failure:** Swapped numeric IDs edit the wrong entity, and missing revision checks silently clobber concurrent writes.

### Rejected by `purs-solid` at compile time

- `Mutation.edit orderSnap { name: "Ada" } :: Mutation.Change UserEntity ...` → domain mismatch (`Order` vs `UserEntity`)
- `Mutation.edit original { id: 2 }` → `Lacks "id"` (identity fields cannot be patched)
- `Mutation.edit original { admin: true }` → field `"admin"` is absent from the snapshot row
- `42 :: Revision.Revision UserEntity` → opaque `Revision` cannot be forged from `Int`

### Safe `purs-solid`

```purescript
renameProfile
  :: Snapshot Refined.UserEntity { name :: String, active :: Boolean }
  -> String
  -> Mutation.Change Refined.UserEntity { name :: String }
renameProfile original draftName =
  -- Keeps original ID + revision; rejects `id`, `revision` or unknown fields
  Mutation.edit original { name: draftName }
```

---

## 8. Exhaustive mutation states and attempt-scoped retries

### Solid 2 + TypeScript (compiles · fails at runtime)

```tsx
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
```

**Runtime failure:** Missing pending/success states, duplicate submissions on double-click, and clicking "Try again" resends edited form input instead of retrying the failed attempt with its idempotency key.

### Rejected by `purs-solid` at compile time

- `Mutation.view m { idle, pending, succeeded }` → missing required branch `"failed"`
- `failed: \_ retry -> ...` on a plain `ServerMutation` → only `Mutation.Retryable` provides `retry`
- `_.retry <$> Mutation.useMutation save` → no standalone retry handle outside the current failed branch

### Safe `purs-solid`

```purescript
issueButton :: Mutation.Retryable String String -> Accessor String -> Setup JSX
issueButton issueTicket name = do
  ticket <- Mutation.useMutation issueTicket
  pure $ Mutation.view ticket
    { idle: H.button { onClick: Event.handle name ticket.run } "Issue ticket"
    , pending: H.button { disabled: true } "Issuing…"
    , succeeded: H.p {}
    -- Retry handler is only available here and reuses the original input + key
    , failed: \_ retry -> H.button { onClick: retry } "Try again"
    }
```

---

## 9. Duplicate-checked keyed arrays, collections and versioned stores

### Solid 2 + TypeScript (compiles · fails at runtime)

```tsx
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
```

**Runtime failure:** Duplicate keys break DOM reuse in `<For>` and `reconcile()`, mutating `row.id` corrupts identity, and out-of-order server snapshots silently resurrect deleted rows.

### Rejected by `purs-solid` at compile time

- `Control.forEachBy rawArray (\_ -> pure empty)` → expects `KeyedArray`, not raw `Array`
- `Store.patch todos id { id: otherId }` → `Lacks "id"` (cannot mutate identity field)
- `Store.patch users orderId { name: "Ada" }` → phantom entity mismatch (`Id Order` vs `UserId`)
- `Store.changes rowRevision nextSnapshot` → row `Revision` cannot stand in for `CollectionRevision`

### Safe `purs-solid`

```purescript
type Todo = { id :: Refined.UserId, title :: String }

todoList :: Array Todo -> Setup JSX
todoList incoming = case Keyed.fromArray @"id" incoming of
  Left (Keyed.DuplicateKey _) -> pure (H.p {} "Duplicate row ID")
  Right valid -> do
    todos <- Store.collection @"id" valid
    pure $ H.ul {} $ Control.forEachRow todos \todo ->
      H.li
        { onClick: Event.handle (_.id <$> todo) \id _ ->
            Store.patch todos id { title: "Done" }
        }
        (_.title <$> todo)
```

---

## 10. SafeUrl, TrustedHtml, non-conflicting bindings and WAI-ARIA

### Solid 2 + TypeScript (compiles · fails at runtime)

```tsx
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
```

**Runtime failure:** `javascript:` URLs execute on click, raw `innerHTML` introduces XSS while clobbering children, and invalid ARIA strings break assistive tech silently.

### Rejected by `purs-solid` at compile time

- `H.a { href: rawString } "Website"` → expects `SafeUrl`, not `String`
- `H.p { innerHTML: bio } "Fallback"` → `innerHTML` is forbidden; `DOM.html` requires `TrustedHtml` as the sole child
- `H.input { bindValue: input, value: "x" }` → `Lacks "value"` (`bindValue` reserves `value`, `onInput`, `onValueInput`)
- `H.input { "aria-expanded": "yes" }` → `Could not match type String with type Boolean`

### Safe `purs-solid`

```purescript
profileBanner :: Refined.SafeUrl -> String -> Binding String -> Accessor Boolean -> JSX
profileBanner url bio input isOpen =
  H.div { "aria-live": Aria.Polite }
    [ H.a { href: url } "Website"
    , H.p {} (html (sanitize bio))
    , H.input { bindValue: input, "aria-expanded": isOpen }
    ]
```

---

## 11. Shared wire codecs, finite numbers and typed request registries

### Solid 2 + TypeScript (compiles · fails at runtime)

```tsx
interface Order { id: number; amount: number; note?: string | null }

function parseOrders(raw: string): Order[] {
  // Compiles in TS: trusts wire shape blindly; NaN serializes as null
  return JSON.parse(raw) as Order[];
}

// In middleware / server handler: event.locals is untyped
function readGreeter(event: RequestEvent): string {
  return event.locals.greter; // Typo compiles silently -> undefined at runtime
}
```

**Runtime failure:** Malformed wire payloads crash inside UI code, `NaN`/`Infinity` silently become `null`, and middleware local typos return `undefined`.

### Rejected by `purs-solid` at compile time

- `Codec.derived :: Codec.Codec Number` → rejected (`Refined.FiniteNumber` required)
- `Codec.derived :: Codec.Codec (Nullable String)` → rejected (`Use Maybe`)
- `Request.readLocal @"greter" locals event` → registry lacks label `"greter"`
- `Request.writeLocal @"greeter" locals 1 event` → `Could not match type Int with type String`

### Safe `purs-solid`

```purescript
data Order

type OrderRow =
  { id :: Refined.Id Order
  , amount :: Refined.FiniteNumber
  , note :: Maybe (Maybe String)
  }

parseOrders :: String -> Either String (Array OrderRow)
parseOrders = Boundary.parse (Codec.derived :: Codec.Codec (Array OrderRow))

locals :: Request.Registry "docs-compare" (greeter :: Codec.Codec String)
locals = Request.registry @"docs-compare" { greeter: Codec.string }

readGreeter :: Request.RequestEvent -> Effect (Maybe String)
readGreeter = Request.readLocal @"greeter" locals
```

---

## 12. Rendering environments, hydration snapshots and typed feature flags

### Solid 2 + TypeScript (compiles · fails at runtime)

```tsx
function Banner({ flags }: { flags: Record<string, boolean> }) {
  // Compiles in TS: crashes on server or mismatches during hydration
  const width = window.innerWidth;
  const now = Date.now();
  // Compiles in TS: misspelled flag key silently evaluates to undefined
  const premium = flags["premuim"];

  return <h1 data-w={width}>{premium ? `Pro (${now})` : "Free"}</h1>;
}
```

**Runtime failure:** `window.innerWidth` throws on the server, `Date.now()` diverges between SSR and hydration, and misspelled feature flags evaluate to `undefined`.

### Rejected by `purs-solid` at compile time

- `Browser.windowWidth` inside universal `Setup` → cannot match `Universal` with `Browser`
- `Response.httpStatus 404` inside `Component.browserComponent` → requires `ServerResponse`
- `Render.flag @"premuim"` → flag schema lacks label `"premuim"`
- `Render.locale` outside `Application.component` → requires `AppSetup`

### Safe `purs-solid`

```purescript
type Flags = (premium :: Boolean)

banner :: Application.Component Flags {}
banner = Application.component \_ -> do
  now <- Render.now
  premium <- Render.flag @"premium"
  width /\ setWidth <- Application.setup (createSignal 0)
  Application.setup (onSettled (Browser.onResize (set setWidth <<< _.width)))
  pure $ H.h1 { "data-w": show <$> width }
    (if premium then "Pro (" <> show now <> ")" else "Free")
```

---

## 13. Isolated escape hatches and strict CI auditing

### Solid 2 + TypeScript (compiles · fails at runtime)

```tsx
// Compiles in TS: any file in the app or a transitive dependency can bypass
// reactivity, inject raw HTML, or cast away types with no build-time audit
function Widget({ raw }: { raw: unknown }) {
  const snapshot = untrack(() => count());
  const html = (raw as any).markup;
  return <div innerHTML={html}>{snapshot}</div>;
}
```

**Runtime failure:** Any feature file or third-party module can introduce `untrack()`, `innerHTML` or `as any` with no build-time boundary.

### Rejected by `purs-solid` at compile time & CI

- Unreviewed `import Solid.Unsafe` or `import Solid.Internal.*` → rejected by `purs-solid check --strict src`
- Forged protected type class instances (`DOM.ToBinding`, `Keyed.StableIdentity`, `Store.SelectorKey`, `Store.StoreCursor`) → rejected by `purs` and the checker
- Duplicate `Request.Registry` namespaces or unlisted transitive dependencies → rejected by `purs-solid check --strict src`

### Safe `purs-solid`

```sh
spago build
purs-solid check --strict src
```

Escape hatches live outside core `purs-solid` in the optional `purs-solid-unsafe` package. Any reviewed FFI or `Solid.Unsafe` adapter is pinned by SHA-256 in [purs-solid.audit.json](../purs-solid.audit.json) — editing either the `.purs` or `.js` file invalidates the digest until re-reviewed.

See [docs/type-safety.md](type-safety.md) for the full phase table and 0.3.0 migration reference, and [docs/design.md](design.md) for runtime architecture and FFI rules.
