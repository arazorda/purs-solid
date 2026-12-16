# Migrating to the stricter Solid 2 bindings

These changes break the 0.2.0 API. Use the PureScript library and the Vite wrapper from the same revision. This workspace tests [Solid 2.0.5](https://github.com/solidjs/solid/releases/tag/solid-js%402.0.5) and @solidjs/web 2.0.5.

## Choose a phase for each operation

| Where the code runs | Type | What belongs there |
| --- | --- | --- |
| Component body or owned root | `Setup` | Allocate signals, memos and refs, register lifecycle callbacks |
| Tracked computation | `Accessor a` or `Async a` | Read dependencies and derive a value |
| Effect apply step, render effect, ref callback | `Sink` | Log, update an external ref, change a DOM attribute, install a listener |
| Effect teardown or `onCleanup` | `Cleanup` | Release a resource or update a bookkeeping ref |
| Cancellable asynchronous work | `Load` | Run a server read or wait with `Solid.Async.delay` |
| Event handler or action | `Effect` or `Action` | Write signals with `set`, `modify` or `modify_` |

`Setup`, `Sink`, `Cleanup` and `Load` have no general `MonadEffect` lift. `Load` also has no `MonadAff` lift. Signal writes require `CanWrite`, which has instances for `Effect` and `Action`. Passing a setter to an effect, starting a root in its apply step or writing in `onCleanup` therefore fails to compile. A browser-only `onSettled` callback and its returned teardown still run in `Effect`.

Use an accessor for a derived value. Use `createMemo` to cache it or `createWritableMemo` to allow a local override until a dependency changes. [Solid explains the risks of copying state with effects](https://docs.solidjs.com/guides/avoid-unnecessary-effects/).

```purescript
count /\ setCount <- createSignal 0
doubled <- createMemo ((_ * 2) <$> count)
createEffect_ (show <$> doubled) Scope.setTitle
pure $ H.button { onClick: \_ -> modify_ setCount (_ + 1) } (show <$> doubled)
```

`Scope.listen` installs a listener in a sink. Its callback runs later in `Effect`, so it may write. Return the cleanup from `createEffect` to remove the listener before the next installation and on disposal.

```purescript
createEffect target \node ->
  Scope.listen node (EventType "click") \_ -> modify_ setCount (_ + 1)
```

Use `Setup.newRef` in place of `liftSetup (Ref.new value)`. Use `Scope.writeRef`, `Scope.modifyRef` and `Scope.cleanupRef` for nonreactive bookkeeping. For a detached root with a bounded lifetime, `withRoot setup use` disposes on success, exception or cancellation of `use`. `runWithOwner` returns `Nothing` if disposal has already happened.

## Keep reads reactive

Pass an `Accessor` straight to a view or map over it. For an independent signal seeded once from a reactive input, use `createSignalFrom`. The old `sample` and `untrack` live in `Solid.Unsafe`.

In handlers, replace `get` with `getCommitted` only when the committed snapshot is intended. Immediately after a batched write this may be the old value. `modify setter update` returns the new value, including earlier writes in the same batch. The type system allows intentional [committed reads](https://docs.solidjs.com/reference/solid-js/reactivity/create-signal/) in any order.

## Load before rendering

Capture every reactive dependency in the tracked expression that constructs the `Load`. [Reads after suspension cannot subscribe](https://docs.solidjs.com/reference/solid-js/diagnostics/untracked-read-after-await/). For a server function, use `Solid.Start.ServerFunction.load` in a loader and `call` in ordinary `Aff`.

```purescript
profile :: Component.Component { id :: Accessor Int }
profile = Component.component \props -> do
  user /\ reload <- createAsync (Server.load getUser <$> props.id)
  pure $ Control.await (H.p {} "Loading…") user \ready ->
    H.section {}
      [ H.h2 {} (_.name <$> ready)
      , H.button { onClick: \_ -> refresh reload } "Reload"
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

Every field is required on the wire. Extra fields are ignored. `maybe` uses a zero- or one-element array, preserving nested absences. `Codec.wrapped` lifts a codec through a `Newtype`. For `data Status = Online | Offline String`, derive `Generic Status _` and use `Codec.generic (Codec.sum Codec.nullary (Codec.constructor Codec.string))`. Constructor order is part of that wire format. Keep server and client schemas in sync. `Async.onLoad` takes a `Sink Unit` for instrumentation that runs only when a load starts.

## Share handles across requests safely

Declare one registry per application namespace. Import the same declaration in middleware and server functions. Values stay on the current request. The compiler checks names and value types against the schema.

```purescript
locals :: Request.Registry (greeter :: Codec.Codec String)
locals = Request.registry "start-mode" { greeter: Codec.string }

-- In middleware
Request.writeLocal @"greeter" locals "the server" event

-- In the server function
greeter <- liftEffect (Request.readLocal @"greeter" locals event)
```

A missing entry returns `Nothing`. Separately compiled registries using the same namespace and label address the same entry. A value that fails decoding raises an exception. Use different namespaces for independent applications.

Allocate `createContext name default`, `Request.localKey name` for non-serializable handles, and client-local `Query.query name load` in `Effect`. Share the returned handle. Two allocations with the same name are independent. Use `queryServer` for a cache identity that travels between server and client. Keep mutable context defaults request-local on the server. `Path`, `Registry` and `LocalKey` have nominal roles.

## Validate derived keys once

`forEachBy`, `mapArrayBy` and `reconcileBy` consume a `KeyedArray k a`. Validate each new array before publishing it to a signal or updating a store.

```purescript
case Keyed.keyedBy _.id incoming of
  Left (Keyed.DuplicateKey id) -> reportDuplicate id
  Right rows -> set setRows rows

-- In the view, rows is an Accessor (KeyedArray Int Todo)
Control.forEachBy rows \row -> pure (H.li {} (_.title <$> row))
```

Validation returns the first duplicate in every build. `Keyed.filter` preserves keys. After changing values, validate the new array again. For JSON input, `Codec.decodeKeyedArray _.id rowCodec` checks the wire shape before validating keys. The projection belongs to the caller. Use primitive keys, stable store cursors or `Newtype` wrappers over them. Rebuilding a record changes [its reference identity](https://docs.solidjs.com/reference/solid-js/components-jsx/for/). `forEachByReference` and `mapArrayByReference` explicitly use reference identity. The compiler cannot verify that a key keeps identifying the same entity across separate updates.

## Construct one consistent element

```purescript
query <- createBinding ""
pure $ H.div {}
  [ H.input { bindValue: query }
  , H.p {} (bindingValue query)
  ]
```

- `createBinding` pairs the read and write sides. `bindingSetter` supports programmatic updates. `customBinding` explicitly joins independent sources. A plain signal tuple cannot be passed to `bindValue` or `bindChecked`.
- `bindValue` reserves `value`, `onInput` and `onValueInput`. `bindChecked` reserves `checked`, `onChange` and `onCheckedChange`. For manual control, use `onValueInput` or `onCheckedChange` to receive the captured value. Generic `targetValue` and `targetChecked` return `Maybe` because the current target can be missing or unsuitable.
- Give a non-void element one child form. Use `H.div {} message` for escaped text. For rich content install `sanitize-html` and use `H.div {} (html (sanitize source))` from `Solid.DOM` and `Solid.Sanitize`. [Solid writes raw HTML verbatim](https://docs.solidjs.com/reference/solid-web/jsx-properties/inner-html/). The SSR stream writers in `onCompleteShell` and `onCompleteAll` also require trusted content and run in `Sink`. The sanitizer allows a small set of formatting tags and links. The `html` form occupies the entire child slot. Ordinary props cannot include `children`, `innerHTML` or `textContent`.
- `jsElement` requires every declared JS prop except `Maybe` fields. The foreign declaration still has to match the JavaScript implementation.

## Import lazy views by value

```purescript
import App.Settings as Settings

settings = Component.lazy Settings.page
view = Component.element settings { user, fallback: text "Loading settings…" }
```

`lazy` and `clientOnly` infer props from the actual export and reserve `fallback` for the wrapper. Use `clientOnly` for browser-only rendering. Defer child routes with `Router.layoutLazy @"/admin" (Router.lazyRoutes Admin.routes) render`. Pass direct qualified exports for Vite to split the module. Sharing the module with eager code keeps an eager import. Outside the transform the reference is loaded eagerly and the wrapper still renders asynchronously.

## Limits and verification

The core package does not include `Solid.Unsafe`. Add the optional `purs-solid-unsafe` workspace package only to integrations that need it. `Unsafe.load` adapts an existing `Aff`, `Unsafe.trustHtml` bypasses sanitization, and `Unsafe.codec` accepts a handwritten encoder and decoder. Test custom round trips and malformed inputs. The documentation site renders highlighted tokens as text and embeds independently rendered roots with `SSR.renderChild`.

The compiler graph check rejects unsafe imports, `Solid.Internal.*` imports and adjacent JavaScript FFI in the examples and site. Core cannot import `Solid.Unsafe`. Downstream projects can apply the same check in CI. PureScript does not make internal modules private.

The compiler cannot prove that external callbacks never trigger events, that a codec round-trips, or that server and browser data agree. Keep development diagnostics enabled. [Compiler examples](../test/types/run-types.mjs) cover accepted and rejected programs. Run `npm run test:all` for the compiler checks, runtime tests, SSR, hydration and Vite integration, and `npm run test:purescript:es` for the alternate backend.
