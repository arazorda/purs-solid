# Migrating to the stricter Solid 2 bindings

These changes break the 0.2.0 API. Use the PureScript library and the Vite wrapper from the same revision. This workspace tests [Solid 2.0.5](https://github.com/solidjs/solid/releases/tag/solid-js%402.0.5) and @solidjs/web 2.0.5.

## Choose a phase for each operation

| Where the code runs | Type | What belongs there |
| --- | --- | --- |
| Component body | `Setup` | Allocate signals and register lifecycle callbacks |
| Scoped component | `Component.Owned s` | Cache computations tied to this mount |
| Detached root | `Root.Region s` | Create and consume sources and writers scoped to `s` |
| Tracked computation | `Accessor a` or `Async a` | Read dependencies and derive a value |
| External operation or ref callback | `Sink` | Log, update an external ref or set a data attribute |
| Effect apply step | `Managed` | Acquire resources, register cleanup, perform sink operations |
| Effect teardown or `onCleanup` | `Cleanup` | Release resources or update a bookkeeping ref |
| Cancellable asynchronous work | `Load` | Run a server read or wait with `Solid.Async.delay` |
| Event write phase | `Event` | Update signals, navigate, dispatch actions |
| Browser mount | `Settled` | Write initial state or install managed subscriptions |

These phases have no general `MonadEffect` lift. `Load` also excludes `MonadAff`. `CanWrite` permits writes in `Event`, `Settled`, `Action` and ordinary `Effect`. Passing a setter to an effect apply step or writing in `onCleanup` fails to compile.

Use an accessor for a derived value. Use `createMemo` to cache it or `createWritableMemo` to allow a local override until a dependency changes. [Solid explains the risks of copying state with effects](https://docs.solidjs.com/guides/avoid-unnecessary-effects/).

```purescript
counter = Component.scoped \_ -> do
  count /\ setCount <- createSignal 0
  doubled <- createMemo ((_ * 2) <$> count)
  observeMemo doubled (Scope.perform <<< Scope.setTitle <<< show)
  pure $ H.button { onClick: Event.handler \_ -> modify_ setCount (_ + 1) } (show <$> doubled)
```

`Component.scoped` introduces a fresh region `s`. A `Memo s Accessor a` can feed text, attributes, `Control.whenMemo` and `observeMemo`. Use `deriveMemo` after mapping for another cached computation, `setMemo` for local overrides and `Control.awaitMemo` for async memos. Lift ordinary setup with `Component.setup`. Inside an existing branch use `Component.region do ...` to return JSX from a fresh region. There is no public conversion from a memo to a general accessor.

Install event-producing work with `Lifecycle.onSettled`. This includes `listen`, `interval`, `timeout`, `observeSize` and `subscribe`. A reactive apply step cannot schedule an event to write its input back through a timer. Both phases support `abortSignal`. Resources release in reverse order before the next installation, on disposal and after partial acquisition failure. Use `Scope.perform` for a sink operation and `Scope.release` for extra cleanup. For a single sink operation, `createEffect_` remains available.

```purescript
Lifecycle.onSettled do
  Scope.listen node (EventType "click") \_ -> modify_ setCount (_ + 1)
```

Use `Setup.newRef` in place of `liftSetup (Ref.new value)`. Use `Scope.writeRef`, `Scope.modifyRef` and `Scope.cleanupRef` for nonreactive bookkeeping. Safe ref writes accept the same inspectable data as `loadingOn`. A nested accessor, memo or callback cannot be stashed in an external ref through these helpers. For a detached graph, `Root.withRoot` brackets a fresh region on success, exception and cancellation. No public operation converts its values to ordinary accessors or setters.

```purescript
result <- Root.withRoot do
  input /\ writer <- Root.signal 1
  doubled <- Root.memo ((_ * 2) <$> input)
  Root.write writer 3
  Root.flush
  Root.read doubled
```

Returning `doubled`, `writer` or an owner for use in another root fails to type-check. Component memo handles are scoped separately. Closures can still capture a handle, so memo reads and writes also check for a disposed owner at runtime. Other handles such as store projections and third-party callbacks still rely on Solid for disposal. The old unscoped root and owner operations live in `Solid.Unsafe`.

## Keep reads reactive

`Control.caseOn _.id rows \id latest -> ...` passes the discriminator and the current accessor. Render `_.title <$> latest` to reflect title changes even when the ID stays the same.

Pass an `Accessor` straight to a view or map over it. For an independent signal seeded once from a reactive input, use `createSignalFrom`. The old `sample` and `untrack` live in `Solid.Unsafe`.

Use `Event.handler` for writes alone. When you need a [committed snapshot](https://docs.solidjs.com/reference/solid-js/reactivity/create-signal/), capture the accessor with `Event.handle` before entering the write phase. Combine several inputs applicatively. `Dispatch` can only be executed by the event adapter. A handler cannot sequence another dispatch after a write.

```purescript
H.button
  { onClick: Event.handle step \amount _ -> modify_ setCount (_ + amount) }
  "Add step"
```

`modify` returns the latest value, including earlier writes in the same batch. Ordinary `Effect` still allows `getCommitted`. Choose the concurrency policy once during setup. A task belongs to its setup owner and each result is delivered in a fresh event.

```purescript
task <- Event.createTask Event.Latest
pure $ H.button
  { onClick: Event.handler \_ -> Event.send task loadProfile receiveProfile }
  "Reload"
```

- `Latest` cancels earlier work and ignores superseded results. Use a separate task for each independent input.
- `Queue` starts each submission after its predecessor finishes. `Parallel` allows responses in completion order.
- `Action.dispatch task steps input receive` uses the same policy. Use `Action.await` with a `Load` and call typed setters directly. Arbitrary `liftEffect` and `liftAff` are unavailable inside an action.
- `Router.Action.useSubmit Event.Queue rename` allocates its own task. A redirect that disposes the page suppresses its callback. Cancellation stops delivery and requests cancellation of the running fiber. It cannot undo external work already accepted by a server or force an uncancellable promise to stop.
- `Event.sendDetached` explicitly lets a load and its callback outlive the component. Keep owner-bound handles out of that callback.

## Load before rendering

Capture every reactive dependency in the tracked expression that constructs the `Load`. [Reads after suspension cannot subscribe](https://docs.solidjs.com/reference/solid-js/diagnostics/untracked-read-after-await/). For a server function, use `Solid.Start.ServerFunction.load` in a loader and `call` in ordinary `Aff`.

```purescript
profile :: Component.Component { id :: Accessor Int }
profile = Component.component \props -> do
  user /\ reload <- createAsync (Server.load getUser <$> props.id)
  pure $ Control.await (H.p {} "Loading…") user \ready ->
    H.section {}
      [ H.h2 {} (_.name <$> ready)
      , H.button { onClick: Event.handler \_ -> refresh reload } "Reload"
      ]
```

- `createAsync` accepts `Accessor (Load a)`. Use `createAsyncFrom` for an `Async (Load a)` that depends on another pending result. Superseded work is cancelled. `Store.createProjectionAsync` accepts a loader that produces a store update.
- `Store.createSelector` preserves readiness. An `Async a` produces predicates of type `a -> Async Boolean`. Memos preserve the same distinction.
- Text, DOM attributes and ordinary control flow consume ready values. `Control.await` installs a fallback and supplies an `Accessor` to its view. `awaitStore` supplies a ready store. `awaitOn` shows the fallback again when its dependencies change. Supply `loadingValue` to `createAsyncWith` for an accessor available immediately, or use `resolve` in `Aff`.
- `loadingOn` and `awaitOn` track the reads in their first argument. [Solid ignores the result](https://docs.solidjs.com/reference/solid-js/components-jsx/loading/). Use `({ page: _, filter: _ } <$> page <*> filter)` for multiple dependencies. Functions and nested accessors are rejected directly and through records, arrays, tuples, `Maybe`, `Either` and `Nullable`. For a custom sum, product or newtype, derive `Generic` so the compiler can check every field of every constructor. Opaque types fail the check. Project recursive data to a finite dependency such as an ID or revision.
- `refreshAff` returns the application value, decoding a `withCodec` result or taking a snapshot of a projected store. Failed decoding rejects the `Aff`. `refresh` and `affects` still operate on the underlying [Solid refresh target](https://docs.solidjs.com/reference/solid-js/lifecycle-actions/refresh/). A promise stored in a synchronous memo remains data.

For a cached read, replace `runQuery` inside an asynchronous callback with `Query.createQuery query args` or `Query.createQueryWith options query args` in `Setup`. The arguments are an accessor. The query starts while the [router reader](https://docs.solidjs.com/reference/solid-router/data/) is active. `prefetch` remains available for route preloading.

## Share one schema across a boundary

`Solid.Codec` pairs an encoder and decoder. Replace `withCodec encode decode` with `withCodec codec`.

```purescript
userCodec :: Codec.Codec { id :: Int, roles :: Array String, active :: Maybe Boolean }
userCodec = Codec.record
  { id: Codec.int
  , roles: Codec.array Codec.string
  , active: Codec.maybe Codec.boolean
  }
```

Every field is required on the wire. Extra fields are ignored. `maybe` uses a zero- or one-element array, preserving nested absences. `Codec.wrapped` lifts a codec through a `Newtype`. For `data Status = Online | Offline String`, derive `Generic Status _` and use `Codec.generic (Codec.sum Codec.nullary (Codec.constructor Codec.string))`. The wire representation uses constructor names and payloads. Reordering constructors preserves the format. Renaming one requires a migration. `Codec.versioned @"2" codec` rejects other versions. With `Codec.migrate @"1" @"2" old upgrade current`, reads accept either declared version and writes always use version 2. An invalid version 2 payload never retries the older decoder.

`Serializable` now supplies a codec for server function inputs and results, router queries, mutations and `Async.serialized`. An invalid payload fails before user code receives the typed value. Use `serverMutation` for a server function returning `Reply`. The adapter preserves redirects, status and headers. `Async.onLoad` takes a `Sink Unit` for instrumentation that runs only when a load starts.

Use `Solid.Boundary.parse` and `stringify` for JSON text. `readStorage` distinguishes missing data from invalid data and storage errors. Use `Solid.Refined` for nonblank strings, positive integers, user IDs, email syntax and HTTP(S) or relative URLs. These constructors and their codecs share the same checks. An accepted URL may still point at an untrusted host. A syntactically valid address may have no mailbox.

## Share handles across requests safely

Declare one registry per application namespace. Import the same declaration in middleware and server functions. Values stay on the current request. The compiler checks names and value types against the schema.

```purescript
locals :: Request.Registry "start-mode" (greeter :: Codec.Codec String)
locals = Request.registry @"start-mode" { greeter: Codec.string }

-- In middleware
Request.writeLocal @"greeter" locals "the server" event

-- In the server function
greeter <- liftEffect (Request.readLocal @"greeter" locals event)
```

A missing entry returns `Nothing`. Separately compiled registries using the same namespace and label address the same entry. A value that fails decoding raises an exception. Use different namespaces for independent applications.

Allocate `createContext name default`, `Request.localKey name` for non-serializable handles, and client-local `Query.query name load` in `Effect`. Share the returned handle. Two allocations with the same name are independent. Use `queryServer` for a cache identity that travels between server and client. Keep mutable context defaults request-local on the server. `Path`, `Registry` and `LocalKey` have nominal roles.

## Validate derived keys once

`forEachBy`, `mapArrayBy` and `reconcileBy` consume a `KeyedArray field k a`. Validate each new array before publishing it to a signal or updating a store.

```purescript
case Keyed.fromArray @"id" incoming of
  Left (Keyed.DuplicateKey id) -> reportDuplicate id
  Right rows -> set setRows rows

-- In the view, rows is an Accessor (KeyedArray "id" Int Todo)
Control.forEachBy rows \row -> pure (H.li {} (_.title <$> row))
```

Create a keyed store with `store /\ writer <- Store.createKeyedStore rows`. Pass the next checked collection to `Store.reconcileBy writer nextRows`. The writer retains the identity field, so ordinary `Store.update` and collections keyed by a different field fail to type-check. Use `Store.createStore` for arrays intended for unrestricted updates. `Store.Cursor` also carries readiness. A custom instance can no longer turn an effect or an async cursor into a ready reader.

Validation returns the first duplicate in every build. `Keyed.insert` checks only the new key, and `Keyed.update 42 { title: "Edited" }` accepts only fields other than the key. `filter`, `remove` and `sortBy` preserve checked identities. `Codec.decodeKeyedArray @"id" rowCodec` checks the wire shape before validating keys. `forEachByReference` and `mapArrayByReference` require opaque handles from `Keyed.reference`. Allocate each handle once and reuse it when moving a row. The compiler cannot tell whether a fresh server snapshot reuses an ID for the same real-world entity.

## Construct one consistent element

```purescript
query <- createBinding ""
pure $ H.div {}
  [ H.input { bindValue: query }
  , H.p {} (bindingValue query)
  ]
```

- URL properties including `href`, `src`, `action` and `poster` require `SafeUrl` or a reactive equivalent. Handle the result of `Refined.safeUrl` for external values. `Refined.urlOrHash` is an explicit navigation fallback. `Router.Action.formAction` returns `Either String SafeUrl`. Apply your own origin policy for scripts, frames and form submissions.
- `DOM.customElement` returns `Maybe JSX` and checks a conservative subset of hyphenated tag names. Use standard typed DOM events, `data-*` fields and `"on:pick": DOM.customEvent Codec.int receive` for a validated detail payload. `receive` gets an `Either String Int`. Use `Scope.setDataAttribute "state"` for imperative updates to `data-state`. Arbitrary tags and attribute setters moved to `Solid.Unsafe`.
- `createBinding` pairs the read and write sides. `bindingSetter` supports programmatic updates. `Unsafe.customBinding` joins independent sources at an explicit interop boundary. A plain signal tuple cannot be passed to `bindValue` or `bindChecked`.
- `bindValue` reserves `value`, `onInput` and `onValueInput`. `bindChecked` reserves `checked`, `onChange` and `onCheckedChange`. For manual control, use `onValueInput` or `onCheckedChange` to receive the captured value. Generic `targetValue` and `targetChecked` return `Maybe` because the current target can be missing or unsuitable.
- Give a non-void element one child form. Use `H.div {} message` for escaped text. For rich content install `sanitize-html` and use `H.div {} (html (sanitize source))` from `Solid.DOM` and `Solid.Sanitize`. [Solid writes raw HTML verbatim](https://docs.solidjs.com/reference/solid-web/jsx-properties/inner-html/). The SSR stream writers in `onCompleteShell` and `onCompleteAll` also require trusted content and run in `Sink`. The sanitizer allows a small set of formatting tags and links. The `html` form occupies the entire child slot. Ordinary props cannot include `children`, `innerHTML` or `textContent`.
- `jsElement` requires every declared JS prop except `Maybe` fields. Declare one-argument callbacks as `JS.Callback a` or `JS.Renderer a`. `JS.callback` and `JS.renderer` pass decoded values or errors to the supplied function. The foreign declaration still has to match the JavaScript implementation.

## Share a rendering contract

`JSX` is `View Universal`. `browserComponent` and `serverComponent` use `SetupFor Browser` and `SetupFor Server` respectively. Use `Setup.shared` to lift universal setup into either. Response headers and statuses require server setup. In universal components use `Setup.onServer (httpStatus 404)`, which skips that work in the browser and returns only `Unit`. Render those views through `Web.renderBrowser` and `SSR.renderServer` respectively. `Component.clientOnly` adapts a browser component to a universal one with a required fallback. Hydration requires a universal view.

```purescript
app = Application.application @"profile-v2" userCodec
  (Component.component \props -> pure (H.h1 {} (show props.id)))
```

Share this declaration across the two entry points. `Application.render app props` produces HTML and an encoded JSON value. Pass that value separately to `Application.hydrate app raw element`. Both sides validate the application name and decode the same props before rendering. Never interpolate unescaped JSON into HTML. The contract cannot prove that a component is deterministic across different runtimes.

## Import lazy views by value

```purescript
import App.Settings as Settings

settings = Component.lazy Settings.page
view = Component.element settings { user, fallback: text "Loading settings…" }
```

`lazy` and `clientOnly` infer props from the actual export and reserve `fallback` for the wrapper. Use `clientOnly` for browser-only rendering. Defer child routes with `Router.layoutLazy @"/admin" (Router.lazyRoutes Admin.routes) render`. Pass direct qualified exports for Vite to split the module. Sharing the module with eager code keeps an eager import. Outside the transform the reference is loaded eagerly and the wrapper still renders asynchronously.

## Limits and verification

The core package does not include `Solid.Unsafe`. Add the optional `purs-solid-unsafe` workspace package only to integrations that need it. `Unsafe.load` adapts an existing `Aff`, `Unsafe.trustHtml` bypasses sanitization, and `Unsafe.codec` accepts a handwritten encoder and decoder. Test custom round trips and malformed inputs. The documentation site renders highlighted tokens as text and embeds independently rendered roots with `SSR.renderChild`.

`npm run check:safe` checks the site and examples. In another workspace, run `spago build` with CoreFn output enabled, then run `node path/to/scripts/check-safe.mjs src` with `purs` and `spago` on PATH. Supply all application source directories together. The check follows reachable workspace modules and installed package re-exports. It rejects unsafe and internal imports, JavaScript FFI in application modules, protected Solid dictionary construction, duplicate static registry namespaces and registry declarations it cannot resolve. The bindings and private implementation of installed dependencies remain trusted. Audit those separately. PureScript does not make internal modules private.

The compiler cannot prove that external callbacks never trigger events, that a codec round-trips, or that server and browser data agree. Keep development diagnostics enabled. `Testing.collectDiagnostics` includes `purs-solid:rapid-effect` when one effect runs 100 times within a 100 ms window. This heuristic can flag intentional bursts and miss slower cycles. [Compiler examples](../test/types/run-types.mjs) cover accepted and rejected programs. Run `npm run test:all` for the compiler checks, runtime tests, SSR, hydration and Vite integration, and `npm run test:purescript:es` for the alternate backend.
