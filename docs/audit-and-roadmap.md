# Library Audit & Roadmap

Audit of `purs-solid` (`v0.4.0`) from a library user's perspective, cross-checked against [docs/design.md](design.md), `src/Solid/**`, `vite/**`, `scripts/gen-dom.mjs`, `test/**`, `examples/**`, `site/**`, `dom-indexed@13.0.1`, and the installed Solid 2 ecosystem TypeScript definitions (`solid-js@2.0.5`, `@solidjs/web@2.0.5`, `@solidjs/router@2.0.1`, `@solidjs/meta@2.0.0`, `@solidjs/vite-plugin@3.0.1`).

---

## Executive Summary

Headline blockers and live bugs found beyond `Solid.Meta.meta` missing `property`:

1. **`Solid.Router.RouterOptions.preloadLinks :: Boolean` is broken at runtime** in `@solidjs/router@2.0.1` (expects `LinkPreload` strategy functions like `intentPreload()`, warns on booleans, and preloads nothing).
2. **`H.time { datetime }`, `H.ins { datetime }`, `H.menu { type }`, and `H.menuitem { type }` cannot compile** because `Solid.DOM.AttrValue` is missing instances for `DateTime`, `MenuType`, and `MenuitemType` used by `dom-indexed`.
3. **No conditional/removable attributes (`Maybe a`)** on HTML, SVG, ARIA, `data-*`, or `role` props.
4. **Head & SSR gaps**: `Solid.Meta` omits `property`/`media`/`as`/`integrity`/`crossOrigin`/`fetchPriority`, requires `TrustedHtml` for external `<script src="...">` (tripping strict mode), omits `@solidjs/meta`'s `Head` and `Base`, and `Solid.Web.SSR.renderToStringAsync` drops `<head>` tags entirely.
5. **Start-mode & Vite gaps**: missing `markSafeError` (Solid 2 strips thrown error messages in production), `renderToReadableStream` lacks `onHead`, `RequestEvent` lacks `appendResponseHeader`/`nonce`/`renderMode`, `vite/index.mjs` doesn't support PureScript `start.document`, and `strict` + `moduleSideEffects: false` on `foreign.js` leave no ergonomic CSS/asset import story.

---

## 1. Real-World Blockers & Bugs (Priority 1)

### 1.1 `Solid.Meta` & SSR Head Rendering
- **Missing attributes on `meta`, `link`, `script`, `style`**: `src/Solid/Meta.purs` delegates directly to `dom-indexed` rows (`I.HTMLmeta`, `I.HTMLlink`, `I.HTMLscript`, `I.HTMLstyle`), omitting:
  - `<meta>`: `property` (Open Graph / RDFa), `media` (e.g. light/dark `theme-color`), `itemProp`
  - `<link>`: `as`, `integrity`, `referrerPolicy`, `fetchPriority`, `imageSrcSet`, `imageSizes`, `blocking`, `disabled`, `color`
  - `<script>`: `crossOrigin`, `integrity`, `noModule`, `referrerPolicy`, `fetchPriority`, `blocking` (and `type :: MediaType` makes `"module"` / `"importmap"` awkward)
  - `<style>`: `blocking`
- **External `<script src="...">` trips strict mode**: `Solid.Meta.script :: Record props -> TrustedHtml -> JSX` unconditionally requires a `TrustedHtml` body, forcing `unsafeTrustedHtml ""` (rejected by `vite/strict.mjs`) or importing `sanitize-html`.
- **Missing `@solidjs/meta` `Head` grouping component (and `Base`)**: `@solidjs/meta` exports `Head`, `Base`, and `Stylesheet`. Without `Head`, apps cannot emit multiple same-identity tags (e.g. several `og:image` tags) or replace a layout's head tag set wholesale per route.
- **`renderToStringAsync` and `renderToReadableStream` drop `<head>` tags**: In `src/Solid/Web/SSR.purs` and `src/Solid/Web/SSR.js`, `renderToString` collects `head` via `onHead` and returns `{ html, head }`, whereas `renderToStringAsync` returns only `Aff String` (never passing `onHead`), and `renderToReadableStream` does not expose `onHead`. Embedded hosts rendering fragments into an HTML shell lose all `Solid.Meta` tags.

### 1.2 `Solid.DOM`, `Solid.DOM.HTML`, `Solid.DOM.SVG`
- **Uncompilable `dom-indexed` attributes**: `src/Solid/DOM/AttrValue.purs` lacks `AttrValue` instances for `Data.DateTime.DateTime` (`HTMLtime.datetime`, `HTMLins.datetime`), `MenuType` (`HTMLmenu.type`), and `MenuitemType` (`HTMLmenuitem.type`).
- **No optional/removable attributes (`Maybe a`)**: Neither `AttrValue` nor `src/Solid/Internal/Props.purs` (`data-*`, `aria-*`, `role`) supports `Maybe`. Solid 2 removes attributes whose value is `undefined`. Note: `toText` and `withoutScript` in `src/Solid/Internal/Props.js` must preserve `undefined` when adding `Maybe` support.
- **Missing modern HTML global & element attributes** (absent from `dom-indexed` / `scripts/gen-dom.mjs`):
  - **Global**: `popover`, `inert`, `enterKeyHint`, `inputMode`, `autocapitalize`, `part`, `exportparts`, `slot`, `is`, `translate`, `nonce`, `autofocus`, `itemProp`, `itemScope`, `itemType`, `itemId`, `itemRef`, `property`, `onScroll` (missing on `main`, `section`, `article`, `aside`, `nav`, `header`, `footer`, `dialog`, `details`).
  - **Element-specific**:
    - `<img>`: `loading`, `decoding`, `fetchPriority`, `srcSet`, `sizes`, `referrerPolicy`
    - `<source>`: `srcSet`, `sizes`, `width`, `height` (blocks `<picture>` responsive images)
    - `<iframe>`: `allow`, `allowFullscreen`, `loading`, `referrerPolicy`
    - `<a>`: `referrerPolicy`, `ping`, plus `@solidjs/router` link attributes (`replace`, `noscroll`, `preload`, `state`, `link`)
    - `<button>` / `<input>`: `popoverTarget`, `popoverTargetAction`, `command`, `commandFor`; `<input>`: `capture`, `dirName`, `webkitdirectory`
    - `<details>`: `name`, `onToggle`, `onBeforeToggle`
    - `<dialog>`: `closedBy`, `onCancel`, `onClose`
    - `<video>` / `<audio>`: `playsInline`, `crossOrigin`, `controlsList`, `disablePictureInPicture`, `disableRemotePlayback`
    - `<slot>` / `<template>`: typed as `I.Interactive ()` in `scripts/gen-dom.mjs`, so `<slot name="...">` and `<template shadowRootMode="open">` cannot pass their core attributes
    - `<textarea>` / `<select>`: `autocomplete`, `<textarea>` `minLength`
- **Missing critical DOM events**: `dom-indexed` omits:
  - IME/CJK composition: `onCompositionStart`, `onCompositionUpdate`, `onCompositionEnd` (`Web.UIEvent.CompositionEvent` is already in dependencies)
  - CSS animations & transitions: `onAnimationStart`, `onAnimationEnd`, `onAnimationIteration`, `onAnimationCancel`, `onTransitionStart`, `onTransitionRun`, `onTransitionCancel`
  - Native widgets & lifecycle: `onToggle`, `onBeforeToggle`, `onCancel`, `onClose`, `onSlotChange`, `onScrollEnd`, `onFormData`
- **No `mount` target on `Solid.Control.portal`**: `src/Solid/Control.purs` / `src/Solid/Control.js` hardcode `document.body`, omitting Solid's `mount?: Element | ShadowRoot`.

### 1.3 `Solid.Router`
- **`preloadLinks :: Boolean` is broken in `@solidjs/router@2.0.1`**: `src/Solid/Router.purs` (`RouterOptions.preloadLinks :: Boolean`) passes a boolean directly to `createRouter(options)`. `@solidjs/router` logs a dev warning and ignores booleans; it requires `LinkPreload` strategies (`intentPreload`, `tapPreload`, `viewportPreload`, `eagerPreload`).
- **`layout` cannot preload data**: `Solid.Router.layout` passes `{}` for options (no `layoutWith`), preventing shared session/layout preloading.
- **`routeWith` `preload` omits `location` and `intent`**: `src/Solid/Router.js` discards `location` and `intent`, preventing preloading queries that depend on search params (e.g. `?page=2`).
- **`FormData` file uploads & multi-value fields**: `Solid.Router.Action.getField` (`src/Solid/Router/Action.js`) returns `null` for non-strings (including `File`) and has no `getFields` (`getAll`) or `getFile`/`getFiles`.

### 1.4 `Solid.Start`, `Solid.Sanitize` & Vite Plugin
- **Production error sanitization has no `markSafeError`**: Solid 2 strips all thrown server-function/SSR error messages in production unless marked with `markSafeError` from `@solidjs/web`. Neither `markSafeError` nor `configureServerErrors` / `configureClientErrors` is exposed.
- **No PureScript `start.document` in `vite/index.mjs`**: `vite/index.mjs` only wraps PureScript module names for `start.app` and `start.middleware`, not `start.document` (e.g. setting `<html lang="en">` or body classes), `start.serverSetup`, `start.serverRenderSetup`, or `start.clientSetup`.
- **CSS & static asset imports collide with `strict` and `shake`**: Writing an FFI `.js` file with `import "./app.css"` is rejected by `vite/strict.mjs`, and `vite/index.mjs` (`shake`) sets `moduleSideEffects: false` on all `compiledOutput` (including `foreign.js`), which can tree-shake side-effect CSS imports in production builds.
- **`Solid.Sanitize` is hardcoded**: `src/Solid/Sanitize.js` hardcodes 13 basic tags (stripping headings `h1`–`h6`, `img`, tables, `hr`, `del`, `span`, and `class` on `code`/`pre`) with no `sanitizeWith` configuration option.

---

## 2. High-Value Ergonomic & API Gaps (Priority 2)

### 2.1 `Solid.Control`
- **`forEach` / `forEachBy` / `forEachUnkeyed` drop `index` and `fallback`**: `src/Solid/Control.js` drops `<For>`'s second callback parameter (`index :: Accessor Int` for keyed, `Int` for unkeyed) and omits `fallback :: JSX`.
- **`repeat` omits `from` and `fallback`**.
- **Missing `suspendStore`**: Counterpart to `awaitStore` (matching `suspend`/`await`) to coordinate multiple `AsyncStore`s under one `loading` boundary.
- **Missing `switch` / `match`**: `caseOn` only switches on a single key of one `Accessor a` and passes the un-narrowed `Accessor a`. Wrapping Solid's `Switch`/`Match` handles mutually exclusive conditions and narrowed `Maybe` branches.
- **`reveal` omits `collapsed :: Boolean`** (needed for `Sequential` reveal).

### 2.2 `Solid.Context`, `Solid.Setup`, `Solid.Reactivity`, `Solid.Signal`, `Solid.Async`
- **Default-less `Solid.Context`**: `createContext :: a -> Context a` always requires a default value. Solid 2's canonical pattern for reactive state/services is default-less `createContext<T>()` (throwing `ContextNotFoundError` when unprovided), avoiding `Context (Maybe ...)` boilerplate.
- **`onSettled_` and event-handler `onSettled` / `onFlush`**: `Solid.Setup.onSettled` requires returning a cleanup `Effect Unit` (no `onSettled_`) and cannot be called from `Effect` (event handlers) where Solid 2 supports post-action `onSettled` and transition-escaping `onFlush`.
- **`createDeferred`**: Solid 2's lag-never-lead async memo for dashboards/feeds/search results that shouldn't hold unrelated UI transitions.
- **`createAsync` `refresh` drops its `Promise`, and `loadingValue` is missing**: Solid 2's `refresh` returns a `Promise` for refetch settlement (`refreshAff`), and `MemoOptions.loadingValue` enables non-suspending "commit #0" placeholders.
- **Missing `*With` option variants**: `createWritableMemoWith`, `createOptimisticWith`, `createOptimisticFromWith`, `createRenderEffect_` / `createRenderEffectWith`.

### 2.3 `Solid.Store`
- **No `createAsyncStoreWith` or `createProjectionWith`**: `createAsyncStore` cannot take `ssr: serialized`, `deferStream`, or custom `key`; `createProjection` hardcodes `"id"`.
- **Missing `Update` combinators & `Monoid`**: `Monoid (Update a)` (`mempty`), `atIndex`, `removeAt`, `insertAt`, `unshift`, `swap`, `each`, and `reconcileRecord` (object reconciliation).
- **`createSelector` key limitation & collision trap**: `SelectorKey` only provides `Int` and `String`, yet is exported. Defining an instance for an ADT silently collides every constructor to `"key:[object Object]"` in `src/Solid/Store.js`. Needs `toSelectorKey :: k -> String` on `SelectorKey` or `createSelectorBy`.

### 2.4 `Solid.DOM` & `Solid.DOM.SVG`
- **Composing `class` strings with toggle records**: Currently `class` takes either `String`/`Accessor String` OR a toggle `Record`, not a combination like Solid 2's `["card", props.class, { active }]`. *(Note: CSS custom properties `"--*"` in `style` records already work.)*
- **`customElement` too restrictive**: `src/Solid/DOM.purs` constrains `customElement` to `I.Interactive ()`, rejecting custom web-component attributes and custom events.
- **Event payload specificity & helpers**: `onInput`/`onBeforeInput` use `Event` instead of `InputEvent`; `onSubmit` uses `Event` instead of `SubmitEvent`; `Solid.DOM` only provides `targetValue` and `targetChecked` (missing `targetValueAsNumber`, `targetFiles`, `preventDefault` convenience).
- **`Solid.DOM.SVG` ergonomics**: All SVG attributes are `String`-only (no `Int`/`Number` for `width`/`height`/`x`/`y`/`cx`/`cy`/`r`/`opacity`/`strokeWidth`), and common SVG attributes (`xmlns`, `focusable`, `textDecoration`, `letterSpacing`, `wordSpacing`, `alignmentBaseline`, `shapeRendering`, `spreadMethod`, `stdDeviation`, `in`, `in2`, `result`, `mode`, `values`, `type`, `markerWidth`, `markerHeight`, `refX`, `refY`, `orient`, `clipPathUnits`, `maskUnits`, `patternTransform`) are missing.
- **URL sanitization coverage**: `src/Solid/Internal/Props.js` checks `href`, `src`, `action`, `formaction`, `data`, but omits `poster`, `cite`, and `srcset`.

### 2.5 `Solid.Router`, `Solid.Router.Query`, `Solid.Router.Action`
- **Search param ergonomics**: No `{ replace, scroll }` options on `useSearchParam` setter (pushes history every time), no `getAll` for multi-valued params (`?tag=a&tag=b`), and no atomic multi-param `useSearchParams`.
- **`useNavigate` gaps**: No history delta navigation (`go :: Int -> Effect Unit`), missing `resolve :: Boolean` and `state` in `NavigateOptions`.
- **Active/pending link hooks**: Missing `useLinkState` (`active`, `current`, `pending`) and `pendingLinks` (`links` router option).
- **Granular query invalidation & options**: Missing `queryKeyFor :: Query a b -> a -> QueryKey`, `revalidateAll`, and `useQueryWith` (`deferStream`, `equals`).
- **`FormAction` `Submission` & lifecycle**: Missing `input :: FormData` and `retry :: Effect Unit` on `Submission`, `onSettled` on `FormAction`, and `filter` on `useSubmissions`.
- **Route matching/metadata**: Missing `matchFilters`, `usePreloadRoute`, `useRouteMatches` + route `info`, `useInRouter`, and `singleFlight`/`explicitLinks`/`transformUrl` in `RouterOptions`.

### 2.6 `Solid.Start.*`
- **`RequestEvent`**: Missing `appendResponseHeader`, `setNonce`/`getNonce`, `setRenderMode` (`Stream | Async` — crucial for bots/crawlers needing settled HTML & OG tags), `CookieOptions` `expires` & `partitioned`, `deleteCookie`, and typed `SameSite`.
- **`Solid.Start.Response`**: Missing `httpHeaderAppend`, optional status text on `httpStatus`, `headers` on `ReplyOptions`, and safe handling of calling `ServerFunction.call` on a `Reply`-returning server function (currently opaque on server and unwrapped by Solid's RPC on client).

### 2.7 `Solid.Component.JS`, Testing DX & Packaging
- **`Solid.Component.JS`**: No `Binding` flexibility for `Accessor` props, no automatic `a -> Effect Unit` callback marshalling, no `JsProp (Array JSX)`, and no `toJsComponent` to export PureScript components to JS/TSX.
- **Public testing helpers**: `test/Test/Solid.purs` (`catches`, `reports`, `settle`, `mount`, `shows`, `click`, `input`, diagnostic collector) and `test/setup-dom.mjs` are internal only; downstream apps have no testing utilities or documented recipe.
- **npm packaging**: `package.json` has `"private": true` and no `"files"` allowlist, forcing git-URL installs for `purs-solid/vite`.

---

## 3. Nice-to-Haves & Solid 2 Parity Items (Priority 3)

- **`Solid.Component`**: Expose `.preload()` on `lazy` (and `lazyModule`); add `clientOnly_` for prop-less `JSX`.
- **`Solid.Async`**: Wrap `until` (reactive predicate + timeout/`AbortSignal`) and `from` (external subscriptions / `AsyncIterable`).
- **`Solid.Reactivity` / `Solid.Setup`**: Wrap `createReaction` and `isDisposed`.
- **`Solid.Web` / `Solid.Web.SSR`**: Expose `isDev`, `isHydrating`, `isHydratable`, `onHydrationEnd`, split CSP nonce `{ script, style }`, and `setTrustedTypesPolicy`.
- **`Solid.Router.Query`**: Wrap `liveQuery` and cache helpers (`query.clear`, `query.delete`, `query.set`).
- **`Solid.Internal.Serializable`**: Add `Serializable sender` instances for `Tuple`, `Either`, and `Foreign.Object.Object` so types containing `TrustedHtml` inside those containers remain serializable from `Server`.
- **`Solid.Meta`**: Wrap `Stylesheet` and allow `key` on `title`.
- **`vite/` polish**:
  - Replace writing entry shims into `node_modules/.purs-solid/` (`vite/index.mjs`) with Vite virtual modules.
  - Watch nested `spago.yaml` files in multi-package workspaces (`vite/dev.mjs`).
  - Widen the `views` filter (`vite/index.mjs`) so modules defining views purely with `Solid.Control`/`Solid.JSX` still get HMR.
  - Add `-- | Internal.` doc headers on `Solid.Internal.*` modules for Pursuit.

---

## 4. Intentional Omissions (Do Not Add)

Grounded in [docs/design.md](design.md) and Solid 2's own design:

1. **`MonadEffect Setup` / writing signals in setup**: Deliberately excluded so component bodies cannot write signals during render (`liftSetup` is the audited escape hatch).
2. **Pure `isServer :: Boolean`**: Deliberately `Effect Boolean` so views cannot branch on SSR vs client and trigger hydration mismatches.
3. **`EncodeJson`/`DecodeJson` for `TrustedHtml`, `Serializable Browser TrustedHtml`, `Serializable sender (Maybe (Maybe a))`**: Deliberately rejected at compile time (XSS protection + Argonaut null-collapsing safety).
4. **Mutations in `queryServer` / Reads in `serverFormAction`**: Deliberately rejected via `Read`/`Write` phantom types (CSRF protection on `GET`).
5. **`mergeProps` / `splitProps` / `merge` / `omit` on component props**: PureScript component props are immutable records (`Accessor` carries reactivity), so standard `Record` functions and pattern matching apply.
6. **Solid 1.x removed/deprecated primitives**: `onMount` (→ `onSettled`), `batch` (→ automatic batching + `flush`), `createResource` (→ `createAsync`), `<Index>` (→ `forEachUnkeyed`), `Suspense`/`SuspenseList` (→ `Loading`/`Reveal`), `ErrorBoundary`/`catchError` (→ `Errored` + `createEffectWith { onError }`), `createTrackedEffect`, and `<Dynamic>`.
7. **Unchecked `unsafe*` or FFI without `strict.allow`**: Strict mode is an intentional safety boundary.
8. **Untyped prop spreading on standard HTML elements**: Violates static element row checking (only `customElement` / `Solid.Component.JS` should relax this).

---

## 5. Phased Implementation Plan

### Phase 1 — Correctness Fixes, `Solid.Meta`, and Core DOM/Attribute Foundations
*(Unblocks Open Graph / social meta tags, fixes live bugs, and removes top daily DOM friction.)*

- [x] **`Solid.Meta`** (`src/Solid/Meta.purs`, `src/Solid/Meta.js`):
  - [x] Add `head :: Array JSX -> JSX` (`@solidjs/meta`'s `Head`) and `base` (`Base`)
  - [x] Extend prop rows for `meta` (`property`, `media`, `itemProp`), `link` (`as`, `integrity`, `referrerPolicy`, `fetchPriority`, `imageSrcSet`, `imageSizes`, `blocking`, `disabled`, `color`), `script` (`crossOrigin`, `integrity`, `noModule`, `referrerPolicy`, `fetchPriority`, `blocking`), and `style` (`blocking`)
  - [x] Support external `<script src="...">` without `TrustedHtml` (`externalScript`)
- [x] **`Solid.Web.SSR`** (`src/Solid/Web/SSR.purs`, `src/Solid/Web/SSR.js`):
  - [x] Add `onHead :: String -> Effect Unit` to `RenderOptions`
  - [x] Expose head tags from async rendering via `renderToStringAsyncWithHead`
- [x] **`Solid.DOM.AttrValue` & `Solid.Internal.Props`** (`src/Solid/DOM/AttrValue.purs`, `src/Solid/Internal/Props.purs`, `src/Solid/Internal/Props.js`):
  - [x] Add `AttrValue` instances for `DateTime`, `MenuType`, `MenuitemType` and `PropBinding` support for `Maybe a` / `Accessor (Maybe a)` (`Nothing -> undefined`)
  - [x] Support `Maybe` on `data-*`, `aria-*`, `role`; preserve `undefined` in `toText` and `withoutScript`
  - [x] Add `poster`, `cite`, `srcset`, `imagesrcset` to URL sanitization
- [x] **DOM Codegen** (`scripts/gen-dom.mjs`, regenerated `src/Solid/DOM/HTML.purs`, `src/Solid/DOM/SVG.purs`, `src/Solid/Internal/Names.purs`):
  - [x] Layer `ExtraGlobal` and per-element extra rows for modern HTML attributes (`popover`, `inert`, `enterKeyHint`, `inputMode`, `autocapitalize`, `part`, `exportparts`, `slot`, `is`, `translate`, `nonce`, `itemProp`/`itemScope`/`itemType`, `property`, `onScroll`, `img`/`source`/`iframe`/`a` incl. router link attrs, `button`/`input`/`details`/`dialog`/`video`/`audio`/`slot`/`template`/`textarea`/`select`)
  - [x] Add missing events (`onCompositionStart/Update/End` with `CompositionEvent`, `onAnimationStart/End/Iteration/Cancel`, `onTransitionStart/Run/Cancel`, `onToggle`, `onBeforeToggle`, `onCancel`, `onClose`, `onSlotChange`, `onScrollEnd`, `onFormData`)
  - [x] Expand SVG attributes and support numeric SVG attributes cleanly (`SvgValue`)
- [x] **Fix `Solid.Router.preloadLinks`** (`src/Solid/Router.purs`, `src/Solid/Router.js`):
  - [x] Replace broken `preloadLinks :: Boolean` with `LinkPreload` + `intentPreload`, `tapPreload`, `viewportPreload`, `eagerPreload`

### Phase 2 — High-Impact Router, Control Flow, and Reactivity/Store Ergonomics

- [x] **`Solid.Control`** (`src/Solid/Control.purs`, `src/Solid/Control.js`):
  - [x] Add `portalTo :: Element -> JSX -> JSX`
  - [x] Add indexed & fallback list helpers (`forEachWithIndex`, `forEachByWithIndex`, `forEachUnkeyedWithIndex`, `forEach*Else`, `forEach*WithIndexElse`) and `repeatWith` (`from`, `fallback`)
  - [x] Add `suspendStore`, `switch`/`switchElse`/`match`/`matchMaybe`, and `revealWith` (`collapsed`)
- [x] **`Solid.Context`, `Solid.Setup`, `Solid.Reactivity`, `Solid.Signal`, `Solid.Async`**:
  - [x] Add default-less context (`createRequiredContext`)
  - [x] Add `onSettled_` in `Setup`, plus event-handler `onSettledEffect`, `onFlush`, and `isDisposed`
  - [x] Add `createDeferred` / `createDeferredWith`, `createAsyncWithInitial` (`loadingValue`), and `until` / `untilWith` / `untilJust`
  - [x] Add `createWritableMemoWith` (with `ownedWrite`), `createOptimisticWith`, `createOptimisticFromWith`, `createRenderEffect_` / `createRenderEffectWith` (`RenderEffectOptions`), and `createReaction` (`Reaction` + `track`)
- [x] **`Solid.Store`** (`src/Solid/Store.purs`, `src/Solid/Store.js`):
  - [x] Add `Monoid (Update a)`, `atIndex`, `removeAt`, `insertAt`, `unshift`, `swap`, `each`, and `reconcileRecord`
  - [x] Add `createAsyncStoreWith` (`ssr`, `deferStream`, `key`) and `createProjectionWith` (`key`)
  - [x] Fix `SelectorKey` collision trap (`selectorKey :: key -> String` + `createSelectorBy`)
- [x] **`Solid.Router*`** (`src/Solid/Router.purs`, `src/Solid/Router/Query.purs`, `src/Solid/Router/Action.purs`):
  - [x] Add `layoutWith` (`preload`), expose `location` + `intent` via `preloadWith`, add `useLinkState` + `pendingLinks`, `useInRouter`, `useNavigateGo` (`Int -> Effect Unit`), `usePreloadRoute`, `resolve` in `NavigateOptions`, and `useSearchParams` / `useSearchParamWith` / `useSearchParamAll`
  - [x] Add `queryKeyFor`, `revalidateAll`, and `useQueryWith` (`deferStream`, `equals`)
  - [x] Add `getFields`, `getFile`, `getFiles`, `Submission.input`, `Submission.retry`, `onSettled`, and `useSubmissionsWhere`

### Phase 3 — Start Mode Production Readiness & Sanitization

- [x] **`Solid.Start.RequestEvent`, `Solid.Start.Response` & `Solid.Start.ServerRenderSetup`**:
  - [x] Add `appendResponseHeader`, `setNonce`/`getNonce`, `setRenderMode`, `deleteCookie` (`DeleteCookieOptions`), `CookieOptions` `expires` & `partitioned`, and header-injection validation
  - [x] Add `httpHeaderAppend`, optional status text on `httpStatusWith`, `headers` on `ReplyOptions`
  - [x] Add typed `Solid.Start.ServerRenderSetup` (`ServerRenderSetup`, `ServerRenderSetupFn`, `serverRenderSetup`)
  - [x] Expose `markSafeError`, `configureServerErrors`, and `configureClientErrors` (accepting `Maybe` to allow clearing)
  - [x] Resolve `ServerFunction.call` + `Reply` mismatch (compile-time rejection on `call` + `Write`-only `callReply` with boxed `Nullable` and raw `Response` handling)
- [x] **`Solid.Sanitize`**:
  - [x] Add `sanitizeWith :: SanitizeOptions -> String -> TrustedHtml` preserving safe URL/link defaults, blocking unsafe tags/schemes/`on*`/wildcards, and normalizing whitespace/control characters

### Phase 4 — Vite Plugin, CSS/Assets, JS Interop, Testing DX & Packaging

- [x] **`vite/` plugin**:
  - [x] Support PureScript `start.document`, `serverSetup`, `serverRenderSetup`, and `clientSetup`
  - [x] Fix CSS/asset import story (preserve side effects on `foreign.js` modules importing stylesheets and their companion `index.js`)
  - [x] Keep `node_modules/.purs-solid/` entry shims required by `@solidjs/vite-plugin` root-relative file resolution (verified by `test/vite/run-plugin.mjs` & `docs/design.md`)
  - [x] Watch nested `spago.yaml` files (initial + subsequent builds) with safe path-boundary checks
- [x] **`Solid.Component.JS`**:
  - [x] Support plain values or `Accessor`s on `Accessor` props, `Array JSX`, `Effect Unit` / `a -> Effect Unit` callbacks, and `toJsComponent` (`ExportedJsComponent` with `FromJsProps`)
- [x] **Testing DX & Packaging**:
  - [x] Export reusable testing helpers (`Solid.Test`: `settle`, `wait`, `mount`, `mountWith`, `html`, `element`, `click` with SVG fallback, `input`, `collectDiagnostics`) and reuse from `Test.Solid`
  - [x] Prepare `package.json` (`files` allowlist for `purs-solid/vite`) and add `-- | Internal.` doc headers on `Solid.Internal.*`

### Verification Checklist (Per Phase)

- [x] Add negative type tests in `test/types/run-types.mjs` for every new compile-time guarantee
- [x] Add client/server tests in `test/Test/Client/*`, `test/Test/Server/*`, `test/Test/Elements.purs`, `examples/src/Hydration/App.purs`, `test/hydration/run-hydration.mjs`, and `test/vite/run-plugin.mjs` (verifying compiled/uncompiled view parity and real-browser hydration)
- [x] Run `npm run test:all && npm run test:purescript:es && npm run test:site && npm run format:check`

---

## 6. Open Decisions

1. **Backwards compatibility vs. `0.5.0` breaking cleanups**:
   - `Solid.Router.RouterOptions.preloadLinks`: change `Boolean` → `Array LinkPreload` (breaking type, already broken at runtime).
   - `Solid.Web.SSR.renderToStringAsync`: return `Aff { html :: String, head :: String }` (matching `renderToString`) in `0.5.0`, or add a separate helper to stay non-breaking?
   - `Solid.Meta.script`: split into `script` (external, no `TrustedHtml`) + `inlineScript` (with `TrustedHtml`), or keep `script` as-is and add `scriptSrc` / `externalScript`?
2. **Rollout order**: Start with **Phase 1** in its own PR to immediately unblock Open Graph / social meta tags and fix the live bugs, then follow up with Phases 2–4 incrementally.
