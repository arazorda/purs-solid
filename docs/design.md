# Design

The [migration guide](type-safety.md) explains the guarantees and runtime checks in the Solid 2.0.5 bindings.

## Scope

purs-solid adds type-checked bindings to the public APIs of `solid-js`, `@solidjs/web`, `@solidjs/router`, `@solidjs/meta` and `@solidjs/vite-plugin` start mode.

Runtime logic lives in JS FFI that calls Solid; PureScript supplies the types (rows, instance chains, type-level parsing) and thin calls. PureScript values take the shape Solid expects, so the FFI passes them straight through:

- Options are records with optional fields. The bindings pass through Solid options and translate PureScript-specific values, such as async serialization codecs.
- No ADT → string → JS round trips, and no PureScript ADTs or interpreters on hot paths where a JS check does the job.
- Plain DOM access uses registry bindings (`web-html`, `web-dom`, …).

The runtime renderer delegates SSR and hydration to `dynamic(() => tag, { static: true })`. In the browser it clones one `template` per subtree shape, applies props with `assign` or `spread`, and inserts the remaining children. After assigning static props to anchors or forms, it calls Solid's `claimElement` so the router sees them. The runtime renderer and Vite wrapper attach case-sensitive `on:name` listeners through refs.

In Vite builds (unless `compileViews: false`), `vite/compile.mjs` rewrites element calls in purs or purs-backend-es output into JSX and hands it to Solid's compiler, so Solid owns templates, SSR and hydration there too. It decodes each field from the element's props dictionary by the instance names in `Solid.Internal.Props`, and keeps the field's runtime meaning (the library's own converters, or the field's runtime entry). An element it can't read (props or children that aren't literal) stays a runtime call, and the two mix in one tree. `test:compiled` checks that both paths give the same DOM, server HTML and hydration.

## Rules

1. **Derived values are pure.** Effects acquire resources in `Managed`. Sink operations and cleanup have no signal write capability. Event-producing resources require `Settled`. `Component.scoped` introduces a fresh region for memo readers and writers. `Owned.onSettled` preserves the same region through subscriptions. Detached completions have a separate capability with no reactive writes.
2. **Setup and dispatch are separate.** `Event.handle` samples committed inputs once before the write phase. `Root.withRoot` keeps detached graph handles inside a fresh region. `Event.createTask` ties concurrent submissions to one owner. Transactions suspend only on `Load`.
3. **Async readiness stays in the type.** `createAsync` takes an `Accessor (Load a)` and cancels superseded fibers. Use `await` or `awaitStore` to give views a fallback, or `resolve` in `Aff`. A `loadingValue` gives an `Accessor` immediately. Optimistic writes run inside an `Action` or a router action's `onSubmit` hook.
4. **Passing a prop isn't reading it.** Props are plain records; reactive fields are `Accessor a`.
5. **Views and setup carry an environment.** Response declarations (`httpStatus`, `httpHeader`) require `ServerResponse` (`SetupFor Server` or `ServerDecl`); `Setup.onServer` accepts only non-allocating `ServerDecl` so server-only code cannot shift hydration IDs. Hydration takes a universal view. Adapt browser-only components with `clientOnly` and share validated props through `Solid.Application`.
6. **Stores are updated with typed paths and pure `Update` values**, applied to Solid's draft in the FFI. Non-structural values are marked raw (`markRaw`) before entering a store (`StoreValue`), because Solid 2 proxies class instances and PureScript ADTs are class instances.
7. **Typed DOM.** Validate the whole props row for conflicting bindings before checking individual fields against `dom-indexed`. Text, JSX and `html` are alternative child forms. Only `TrustedHtml` can fill the HTML form. URL fields require `SafeUrl`. Custom events use a codec for their detail payload.
8. **Data crossing a boundary has a codec.** `Serializable` supplies validation for server functions, queries, mutations and serialized async data. Typed request registries decode every read.
9. **Row identities survive edits.** `KeyedArray` tracks its identity field at the type level. Insertion checks uniqueness, and patches cannot change the key. `KeyedSetter` retains the field during reconciliation. A store cursor carries the readiness of its reader in a nominal parameter.
10. **Reads and writes have different capabilities.** `Read` limits query implementations to read adapters. Only queries can enter the router cache. Pages and layouts supply `RouteSetup` for cached reads, navigation, search and router action hooks. Ordinary components receive data or callbacks through props.
11. **Hydration uses a snapshot.** `Application` checks the name, schema version, build and request inputs. Both renders consume the same decoded JSON. `Application.component` and `Application.element` supply it directly through `AppSetup flags`. Only declared Boolean labels are valid in `Render.flag`.
12. **Loading dependencies and ref writes must be inspectable.** The compiler checks primitives, containers, record fields and derived `Generic` representations recursively.
13. **Edits keep their identity.** `Mutation.edit` derives the entity ID and expected revision from a `Snapshot`. The patch is a subset of the value fields. Whole collections carry a different revision type. The adapter must authorize the ID and compare the revision atomically with the write.
14. **Retry belongs to a failed attempt.** `Mutation.view` requires idle, pending, success and failure branches. Only a retryable failure supplies a handler. Starting another attempt or disposing the owner revokes it. The server checks the principal on each attempt. Durable deduplication across workers requires persistent storage.

## FFI rules

- Never import compiled PureScript output from FFI: it breaks under `purs-backend-es`. Build `Maybe` / `Either` on the PureScript side; pass `Nullable` or continuations.
- Use `EffectFn` / `Fn` on hot paths.
- Guard every place Solid overloads on `typeof x === "function"` (signal values, setter arguments, store values, children): PureScript functions are JS functions.
- Errors are `Effect.Exception.Error`.

## Solid 2 behaviour this relies on

- A store keeps an element's proxy (and so its row) across `reconcile` only while something reads that element's fields.
- `purs-solid/vite` adds `"use server"` to compiled modules that re-export `useServer`. Solid's compiler emits references for the client while keeping the implementation on the server. For purs-backend-es output, the wrapper reads the module's public exports from CoreFn.
- Solid's `start.app` and `start.middleware` must be files inside the Vite root with a default export, so the wrapper writes one-line re-exports to `node_modules/.purs-solid/`.
- The middleware adapter receives Solid's request event. The PureScript continuation accepts the request to forward, updates the event, and calls Solid's zero-argument `next()`.
- Server-side `lazy` finds a module's client chunk (to preload it before hydration) through a `$$moduleUrl` export that Solid's JSX transform adds to JSX modules; the wrapper adds it to compiled modules for the server.
- `purs` rewrites a burst of output files per build. In dev the wrapper replaces Vite's per-file updates for compiled output with one reload once the burst settles: the server's modules first, then the browser. Otherwise a page can render on half-updated modules or hydrate against the other version.
- With `renderToStringWithHead`, Solid delivers the title as a script that sets `document.title`.
- The runtime renderer's browser path calls `template`, `insert`, `spread`, `assign`, `addEvent` and `claimElement` from `@solidjs/web`. Solid exports them for its compiled output and doesn't document them, so they are the bindings' most version-sensitive imports; `test:compiled` and `test:browser-smoke` cover them.
- The npm manifest pins the toolchain this repository tests in `devDependencies`; Solid, Vite and the Solid Vite plugin are peer ranges.

## Not bound

- `merge` / `omit`: props are records.
- `createTrackedEffect` (deprecated, breaks rule 1); `createErrorBoundary` / `createLoadingBoundary` / `createRevealOrder` (the control-flow functions cover them).
- `storePath` (typed paths replace it); `defineRoute(s)` / `Router.paths` (`route @path` and `href` replace them).
- Internal and dev exports (`enableExternalSource`, `flatten`, `getObserver`, `$TRACK`, `DEV` / `OBSERVE`).
- `ssrSource` on sync memos, `"hybrid"`, `mapArray`'s `fallback` / `name` (the `*Else` functions cover fallbacks), serializer `plugins`, asset `manifest`, `enableRichArguments`, `live` / `GET`.
