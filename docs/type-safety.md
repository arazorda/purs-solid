# Migrating to the stricter Solid 2 bindings

0.3.0 breaks the 0.2.0 API. Use the PureScript library and the Vite wrapper from the same release (`v0.3.0`). This workspace tests [Solid 2.0.5](https://github.com/solidjs/solid/releases/tag/solid-js%402.0.5) and @solidjs/web 2.0.5. For side-by-side examples of what Solid 2 + TypeScript accepts at compile time versus what `purs-solid` rejects, see [Solid 2 + TypeScript vs. purs-solid](vs-solid-typescript.md).

## Choose a phase for each operation

| Where the code runs | Type | What belongs there |
| --- | --- | --- |
| Component body | `Setup` | Allocate signals and register lifecycle callbacks |
| Route or layout | `Router.RouteSetup` | Read cached queries, use search and navigation, track router actions |
| Application component | `Application.AppSetup flags` | Read the shared render inputs and declared feature flags |
| Scoped component | `Component.Owned s` | Allocate state, tasks and subscriptions tied to this mount |
| Detached root | `Root.Region s` | Create and consume sources and writers scoped to `s` |
| Tracked computation | `Accessor a` or `Async a` | Read dependencies and derive a value |
| External operation or ref callback | `Sink` | Log, update an external ref or set a data attribute |
| Effect apply step | `Managed` | Acquire resources, register cleanup, perform sink operations |
| Effect teardown or `onCleanup` | `Cleanup` | Release resources or update a bookkeeping ref |
| Cancellable asynchronous work | `Load` | Run a server read or wait with `Solid.Async.delay` |
| Event write phase | `Event` | Update signals, navigate, dispatch actions |
| Server query | `Read` | Fetch, compose reads and look up request data |
| Browser mount | `Settled` or `SettledFor s` | Write initial state or install managed subscriptions |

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

Use `Solid.Owned` to keep the signal, task, timer and their callbacks in the same region. The compiler infers the region from the component.

```purescript
clock = Component.scoped \_ -> do
  seconds <- Owned.signal 0
  Owned.onSettled (Scope.interval 1000 (seconds.modify (_ + 1)))
  pure $ H.button { onClick: Event.handler \_ -> seconds.set 0 }
    (show <$> seconds.value)
```

`Owned.async` and `Owned.asyncProjection` return `{ data, refresh }`. Use `Control.awaitMemo` to render the data. `Owned.projection`, `Owned.reaction`, `Owned.subscribe` and `Owned.elementRef` also retain the component region. Use `withElement` from the ref to perform a sink operation while mounted.

In ordinary setup, install event-producing work with `Lifecycle.onSettled`. This includes `listen`, `interval`, `timeout`, `observeSize` and `subscribe`. A reactive apply step cannot schedule an event to write its input back through a timer. Both phases support `abortSignal`. Resources release in reverse order before the next installation, on disposal and after partial acquisition failure. Use `Scope.perform` for a sink operation and `Scope.release` for extra cleanup. For a single sink operation, `createEffect_` remains available.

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

Returning `doubled`, `writer` or an owner for use in another root fails to type-check. Component memo handles are scoped separately. Closures can still capture a handle, so memo reads and writes also check for a disposed owner at runtime. Async readers, projections and DOM callbacks also have runtime guards. Plain signals can outlive a component. Use `Owned.signal` when lifetime matters. Third-party callbacks still need their own disposal contract. The old unscoped root and owner operations live in `Solid.Unsafe`.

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
run <- Event.latest
pure $ H.button
  { onClick: Event.handler \_ -> run loadProfile receiveProfile }
  "Reload"
```

- `Event.latest` abbreviates `Event.send <$> Event.createTask Event.Latest`. `Latest` cancels earlier work and ignores superseded results. Use a separate task for each independent input.
- `Queue` starts each submission after its predecessor finishes. `Parallel` allows responses in completion order.
- `Action.dispatch task steps input receive` uses the same policy. Use `Action.await` with a `Load` and call typed setters directly. Arbitrary `liftEffect` and `liftAff` are unavailable inside an action.
- `Router.Action.useSubmit Event.Queue rename` allocates its own task. Register `Router.Action.onSubmit` and `onSettled` inside `RouteSetup` so hooks clean up when the route leaves. A redirect that disposes the page suppresses its callback. Cancellation stops delivery and requests cancellation of the running fiber. It cannot undo external work already accepted by a server or force an uncancellable promise to stop.
- `Event.lift` lifts an unscoped `Event` into `EventFor s`, `Scope.liftSettled` lifts `Settled` into `SettledFor s`, and `Reactivity.liftTracked` lifts an outer `Accessor` or `Async` into a component region.
- `Event.sendDetached` explicitly lets a load and its callback outlive the component. The result must be inspectable. Its `Detached` callback can use `Event.logDetached` and cannot run setters, DOM operations or tasks.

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
- `loadingOn` and `awaitOn` track the reads in their first argument. [Solid ignores the result](https://docs.solidjs.com/reference/solid-js/components-jsx/loading/). Use `({ page: _, filter: _ } <$> page <*> filter)` for multiple dependencies. Functions and nested accessors are rejected directly and through records, arrays, tuples, `Maybe`, `Either` and `Nullable`. For a custom sum, product or newtype, derive `Generic` so the compiler can check every field of every constructor. Opaque types fail the check. Project recursive data to a finite dependency such as an ID or the integer returned by `Revision.number`.
- `refreshAff` returns the application value, decoding a `withCodec` result or taking a snapshot of a projected store. Failed decoding rejects the `Aff`. `refresh` and `affects` still operate on the underlying [Solid refresh target](https://docs.solidjs.com/reference/solid-js/lifecycle-actions/refresh/). A promise stored in a synchronous memo remains data.

## Run router hooks inside a page

Use `Router.page` for a leaf route. Here `Api.greet` is a `ServerQuery String String`. Mapping over `params` keeps the argument reactive when the URL changes.

```purescript
greeting :: Router.Page (name :: String)
greeting = Router.page \params -> do
  message <- useQuery Api.greet (_.name <$> params)
  pure $ Control.await (H.p {} "Loading…") message.data (H.h1 {})

hello :: Router.Route
hello = Router.route @"/hello/:name" greeting
```

`useQuery` serializes the result for hydration. For a custom cache, call `Query.createQuery query args` or `Query.createQueryWith options query args` in `Router.RouteSetup` while the [router reader](https://docs.solidjs.com/reference/solid-router/data/) is active. `prefetch` remains available for route preloading.

A plain `Component.component` cannot call these hooks, `useNavigate`, `useSearch` or router action hooks. Pass values or callbacks down as props. In a layout, accept `\{ params, children } -> do …` directly so the matched child is available. Use `Router.branch` for a keyed child that needs route hooks and `Setup.shared` for an ordinary `Setup` operation inside a page.

## Separate server reads and writes

Declare a `ServerQuery` with `serverQuery` or `serverQueryWithEvent`. Its `Read` body supports `Read.getText`, `Read.parallel`, `Read.delay`, `Read.fail` and `Read.local`. Move an existing database read into a reviewed adapter using `Unsafe.readAdapter`. Give that adapter read-only database credentials. Restrict outbound URLs to trusted destinations. The type system cannot verify the behavior of an HTTP service.

Use `serverMutation` for a write that returns data. Use `Mutation.idempotentVersioned` to combine optimistic revision checks with idempotent retry deduplication. Use `serverReply` with `serverAction` for a redirect (`SafeUrl`), reload or response with headers. Only a query can go through `load` or the query cache.

### Edit the snapshot the user saw

Return `Read.snapshot userId version profile` from a query. It validates a nonnegative version and binds it to the ID and value. Read them with `Revision.identityOf`, `Revision.revision` and `Revision.value`. Keep the original snapshot when the editor opens, even if a refresh arrives while the user types.

```purescript
rename
  :: Snapshot UserEntity { name :: String, active :: Boolean }
  -> String
  -> Mutation.Change UserEntity { name :: String }
rename original name = Mutation.edit original { name }
```

`Mutation.edit` checks the field names and types against the snapshot. It rejects changes to `id`, `revision` and `expectedRevision`. The entity type follows the edit to the endpoint, so a user edit cannot be submitted to an order endpoint.

```purescript
-- Server module
saveName = Mutation.versioned Database.renameIfCurrent

-- In component setup, with the original snapshot and a draft accessor
save <- Mutation.useMutation Api.saveName
pure $ H.section {}
  [ H.button
      { disabled: save.pending
      , onClick: Event.handle (rename original <$> draft) save.run
      }
      "Save"
  , Mutation.view save
      { idle: empty
      , pending: H.p {} "Saving…"
      , succeeded: case _ of
          Left _ -> H.p {} "This profile changed. Reload before saving."
          Right _ -> H.p {} "Saved"
      , failed: \_ -> H.p {} "Could not save."
      }
  ]
```

In an event, `save.submit (rename original name)` submits the same edit. The database adapter receives the ID, expected `Revision UserEntity` and patch separately. Authorize the ID, compare the revision and write atomically. Return `Left { currentRevision }` for a conflict or `Right result` on success. Both reach `succeeded`. A failed request reaches `failed`. A valid wire format cannot prove who read a snapshot or whether it is current.

### Render every state and retry a failed attempt

Replace the optional result accessor and standalone retry action with `Mutation.view`. Its record requires all four branches. A plain write supplies only an error to `failed`. For a retryable operation, define `issueTicket = Mutation.idempotent Auth.requirePrincipal Database.issueOnce` on the server, then pass the endpoint and a name accessor to this helper.

```purescript
ticketButton :: Mutation.Retryable String String -> Accessor String -> Setup JSX
ticketButton issueTicket name = do
  ticket <- Mutation.useMutation issueTicket
  pure $ Mutation.view ticket
    { idle: H.button { onClick: Event.handle name ticket.run } "Issue ticket"
    , pending: H.button { disabled: true } "Issuing…"
    , succeeded: H.p {}
    , failed: \_ retry -> H.button { onClick: retry } "Try again"
    }
```

Only the current failed attempt supplies a live retry handler. It reuses the original input and key even if the form has changed. A new attempt or disposal invalidates retained handlers. The same hook ignores submissions while one is in flight.

The server checks the principal on every attempt, coalesces concurrent requests and remembers successful results for five minutes per endpoint and process. It rejects a changed payload for a retained key and refuses new keys at 4,096 entries. To cover failures after commit, restarts and multiple workers, save the operation, authenticated principal, key, input and result in the write transaction. See the [Start example](../examples/src/StartMode/App.purs) and its [lost-response test](../test/start/run-start-mode.mjs).

## Share one schema across a boundary

Use `Codec.derived` for serializable data. The following single schema validates a positive entity ID, nested optional values and a finite amount.

```purescript
data Order
type OrderRow =
  { id :: Refined.Id Order
  , amount :: Refined.FiniteNumber
  , note :: Maybe (Maybe String)
  }

orders :: Codec.Codec (Array OrderRow)
orders = Codec.derived
```

Use `Refined.entityId @Order` and `Refined.finiteNumber` to construct values. Automatic codecs reject raw `Number`, `Nullable` and `Json`. Use `Maybe` for optional values, `Either` for tagged results and `Codec.refined` for custom validation. `Codec.decodeDetailed orders raw` returns a failure with a structured path such as `[ Codec.Index 2, Codec.Field "amount" ]`.

`Solid.Codec` pairs an encoder and decoder. Replace `withCodec encode decode` with `withCodec codec`.

```purescript
userCodec :: Codec.Codec { id :: Int, roles :: Array String, active :: Maybe Boolean }
userCodec = Codec.record
  { id: Codec.int
  , roles: Codec.array Codec.string
  , active: Codec.maybe Codec.boolean
  }
```

Every field is required on the wire. Extra fields are ignored. `maybe` uses a zero- or one-element array, preserving nested absences. `Codec.wrapped` lifts a codec through a `Newtype`. For `data Status = Online | Offline String`, derive `Generic Status _` and use `Codec.derivedGeneric` (or `Codec.generic` with `sum`, `product`, `nullary` and `constructor`). The wire representation uses constructor names and payloads. Reordering constructors preserves the format. Renaming one requires a migration. `Codec.versioned @"2" codec` rejects other versions. With `Codec.migrate @"1" @"2" old upgrade current` (and `Codec.migrateFrom @"0" ...` for longer chains), reads accept declared versions and writes always use the current version. An invalid current payload never retries an older decoder.

`Serializable` now supplies a codec for server function inputs and results, router queries, mutations and `Async.serialized`. An invalid payload fails before user code receives the typed value. Use `serverReply` for a server function returning `Reply`. The adapter preserves redirects, status and headers. `Async.onLoad` takes a `Sink Unit` for instrumentation that runs only when a load starts.

Use `Solid.Boundary.parse` and `stringify` for JSON text. `readStorage` distinguishes missing data from invalid data and storage errors. Use `Solid.Refined` for nonblank strings, positive integers, user IDs, email syntax and HTTP(S) or relative URLs. These constructors and their codecs share the same checks. An accepted URL may still point at an untrusted host. A syntactically valid address may have no mailbox.

## Share handles across requests safely

Declare one registry per application namespace. Import the same declaration in middleware and server functions. Values stay on the current request. The compiler checks names and value types against the schema.

```purescript
locals :: Request.Registry "start-mode" (greeter :: Codec.Codec String)
locals = Request.registry @"start-mode" { greeter: Codec.string }

-- In middleware
Request.writeLocal @"greeter" locals "the server" event

-- In the server function
greeter <- Read.local @"greeter" locals event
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

For local edits, put checked rows into a collection. A `Refined.Id Order` cannot be used to update a row keyed by `Refined.UserId`. Patches exclude the identity field.

```purescript
users <- Store.collection @"id" initial
pure $ H.ul {} $ Control.forEachRow users \user ->
  H.li {}
    [ H.span {} (_.name <$> user)
    , H.button
        { onClick: Event.handle (_.id <$> user) \id _ ->
            Store.patch users id { name: "Ada" }
        }
        "Rename"
    ]
```

When the server owns the data, use a versioned collection. Decode revisions with `Codec.derived` as `Collection.CollectionRevision field k row` alongside the server data. The key field, key type and row type must match. A row revision or bare integer cannot stand in for a collection revision. Keep the base revision from the start of the request and supply the complete next snapshot of checked rows.

```purescript
users <- Store.versionedCollection (Collection.snapshot initialRevision initial)

-- In an event
outcome <- Store.applyChanges users
  (Store.changes baseRevision (Collection.snapshot nextRevision nextRows))
```

`Applied` installs the snapshot. `Stale` means a newer revision already won. `Conflict` means the base is ahead, the revision did not advance, or a previously removed key was reused. Both failure cases keep the current rows. Retired IDs are retained for the collection lifetime. Only use this strategy for stable identities and complete snapshots. Filtering and pagination can make a live row look deleted.

## Construct one consistent element

```purescript
query <- createBinding ""
pure $ H.div {}
  [ H.input { bindValue: query }
  , H.p {} (bindingValue query)
  ]
```

- URL properties including `href`, `src`, `action` and `poster` require `SafeUrl` or a reactive equivalent. `Router.href` returns `SafeUrl` directly and `Refined.mailtoUrl` constructs `mailto:` links from a validated `Email`. Handle the result of `Refined.safeUrl` for external values. `Refined.urlOrHash` is an explicit navigation fallback. `Router.Action.formAction` returns `Either String SafeUrl`. Apply your own origin policy for scripts, frames and form submissions.
- `DOM.customElement` returns `Maybe JSX` and checks a conservative subset of hyphenated tag names. Use standard typed DOM events, `data-*` fields and `"on:pick": DOM.customEvent Codec.int receive` for a validated detail payload. `receive` gets an `Either String Int`. Use `Scope.setDataAttribute "state"` for imperative updates to `data-state`. Arbitrary tags and attribute setters moved to `Solid.Unsafe`.
- `createBinding` pairs the read and write sides. `bindingSetter` supports programmatic updates. `Unsafe.customBinding` joins independent sources at an explicit interop boundary. A plain signal tuple cannot be passed to `bindValue` or `bindChecked`.
- `bindValue` reserves `value`, `onInput` and `onValueInput`. `bindChecked` reserves `checked`, `onChange` and `onCheckedChange`. For manual control, use `onValueInput` or `onCheckedChange` to receive the captured value. Generic `targetValue` and `targetChecked` return `Maybe` because the current target can be missing or unsuitable.
- Give a non-void element one child form. Use `H.div {} message` for escaped text. For rich content install `sanitize-html` and use `H.div {} (html (sanitize source))` from `Solid.DOM` and `Solid.Sanitize`. [Solid writes raw HTML verbatim](https://docs.solidjs.com/reference/solid-web/jsx-properties/inner-html/). The SSR stream writers in `onCompleteShell` and `onCompleteAll` also require trusted content and run in `Sink`. The sanitizer allows a small set of formatting tags and links. The `html` form occupies the entire child slot. Ordinary props cannot include `children`, `innerHTML` or `textContent`.
- `jsElement` requires every declared JS prop except `Maybe` fields. Declare one-argument callbacks as `JS.Callback a` or `JS.Renderer a`. `JS.callback` and `JS.renderer` pass decoded values or errors to the supplied function. The foreign declaration still has to match the JavaScript implementation.

## Share a rendering contract

`JSX` is `View Universal`. `browserComponent` and `serverComponent` use `SetupFor Browser` and `SetupFor Server` respectively. Use `Setup.shared` to lift universal setup into either. Response headers and statuses require `ServerResponse` (`SetupFor Server` or `ServerDecl`). In universal components use `Setup.onServer (httpStatus 404)`, which accepts only non-allocating `ServerDecl` operations so server-only code cannot shift hydration IDs. Render those views through `Web.renderBrowser` and `SSR.renderServer` respectively. `Component.clientOnly` adapts a browser component to a universal one with a required fallback. Hydration requires a universal view.

### Declare the request inputs once

Use `Application.component` when a view needs request data. The flag row describes the allowed Boolean fields. A typo in `Render.flag @"premium"`, a missing default or a read in ordinary `Setup` fails to compile. Use `{}` as the defaults when there are no flags.

```purescript
type Flags = (premium :: Boolean)
type Profile = { name :: String }

profile :: Application.Component Flags Profile
profile = Application.component \props -> do
  locale <- Render.locale
  premium <- Render.flag @"premium"
  pure $ H.h1 { lang: locale }
    (if premium then props.name <> " ★" else props.name)

app :: Application.Application "profile" "v2" Flags Profile
app = Application.application @"profile" @"v2" "build-42"
  { premium: false }
  Codec.derived
  profile
```

Use `child <- Application.element profile { name: "Ada" }` in another application component with the same flag schema. Lift ordinary setup with `Application.setup`. Pass the values needed by routes or plain components through props.

Share this declaration across the two entry points. `Application.render app props` produces HTML and an encoded JSON value. Pass that value separately to `Application.hydrate app raw element`. Use the same nonempty build identifier on both sides. Hydration validates the app name, schema version, build, request inputs and props before claiming nodes. When embedding the payload in a script element of type `application/json`, use `Application.scriptData page.props`.

`Application.render` captures the time, locale, time zone and random seed once. Set request-specific flags or locale with `renderWith`. Read these values under the application with `Render.inputs`, `Render.now`, `Render.locale`, `Render.timeZone`, `Render.seed` and `Render.flag`. They are sent to the browser, so keep secrets out of the snapshot. Runtime formatting differences and foreign code can still produce different markup.

```purescript
inputs <- liftEffect (Render.capture { premium: true })
Application.renderWith (inputs { locale = "ka-GE" }) app props
```

`Browser.windowWidth` requires browser setup. For a universal component, start from shared data and subscribe after hydration with `Lifecycle.onSettled (Browser.onResize (set setWidth <<< _.width))`. In scoped components use `Owned.onSettled`.

## Import lazy views by value

```purescript
import App.Settings as Settings

settings = Component.lazy Settings.page
view = Component.element settings { user, fallback: text "Loading settings…" }
```

`lazy` and `clientOnly` infer props from the actual export and reserve `fallback` for the wrapper. Use `clientOnly` for browser-only rendering. Defer child routes with `Router.layoutLazy @"/admin" (Router.lazyRoutes Admin.routes) render`. Pass direct qualified exports for Vite to split the module. Sharing the module with eager code keeps an eager import. Outside the transform the reference is loaded eagerly and the wrapper still renders asynchronously.

## Limits and verification

The core package does not include `Solid.Unsafe`. Add the optional `purs-solid-unsafe` workspace package only to integrations that need it. `Unsafe.load` adapts an existing `Aff`, `Unsafe.trustHtml` bypasses sanitization, and `Unsafe.codec` accepts a handwritten encoder and decoder. Test custom round trips and malformed inputs. The documentation site renders highlighted tokens as text, validates its snippet payload with `Solid.Codec` and `Solid.Boundary`, and hydrates its `Solid.Router` views with `purs-solid/vite` compiled templates.

### Check application imports and interop

Run `npm run check:safe` here. For a consumer project, include CoreFn in the build output and put `spago`, `purs` and the installed `purs-solid` executable on PATH. Run the check against all application directories together.

```sh
spago build
purs-solid check --strict src
```

The checker rejects unsafe and internal imports, unreviewed application FFI, protected Solid instances, duplicate registry namespaces and unresolved registry declarations. PureScript cannot hide internal modules. Run this check after building in CI.

- Strict mode follows reachable implementations, including unlisted dependencies. It follows public re-exports of trusted dependencies. Review exact package versions in [purs-solid.audit.json](../purs-solid.audit.json) against your lockfile. The bindings and those packages' private implementations are trusted.
- For a reviewed adapter, add an entry to `adapters` keyed by the module name. Set `reason`, `foreign` (the list of FFI names) and `sha256`. Use `unsafe: true` only for a reviewed import of `Solid.Unsafe`. Re-exporting that module is forbidden.
- Compute the digest with `adapterDigest(path)` from `purs-solid/check-safe`. It hashes the PureScript file, a zero byte and the sibling JavaScript file if present. Changes to either file require a new review. Review any code the adapter calls as well.

### Diagnose feedback

In development, `Testing.collectDiagnostics` includes `purs-solid:feedback` when a traced write leads back to the same effect. Names on effects and signals make the reported path easier to follow. The trace follows task delivery and the most recent observed input. It can miss indirect or foreign dependencies. `purs-solid:rapid-effect` warns when one effect runs 100 times within a 100 ms window. Both are heuristics.

[Compiler examples](../test/types/run-types.mjs) cover accepted and rejected programs. Run `npm run test:all` for the compiler checks, runtime tests, SSR, hydration and Vite integration, and `npm run test:purescript:es` for the alternate backend.
