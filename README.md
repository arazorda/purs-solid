# purs-solid

PureScript bindings for [Solid 2.0](https://github.com/solidjs/solid): fine-grained reactivity, rendering, SSR and hydration, the router, head tags and start mode.

The bindings use Solid's public APIs while moving runtime conventions into the type system: capability-scoped phases (`Setup`, `Owned s`, `RouteSetup`, `AppSetup`, `ServerDecl`, `Managed`, `Settled`, `Event`, `Load`, `Read`, `Action`), rank-2 regions (`Component.scoped`, `Root.withRoot`), validated boundaries (`SafeUrl`, `TrustedHtml`, `Codec`), and a strict static import checker (`purs-solid check --strict`) that isolates escape hatches in the optional `purs-solid-unsafe` package. See [Solid 2 + TypeScript vs. purs-solid](docs/vs-solid-typescript.md), the [type-safety and migration guide](docs/type-safety.md), and [design notes](docs/design.md).

[Guide](https://purs-solid.vercel.app/docs/) · [API reference](https://purs-solid.vercel.app/api/) · [Pursuit](https://pursuit.purescript.org/packages/purescript-purs-solid/0.3.0) · [Compiled examples](site/src/Site/Samples/Boundaries.purs)

> 0.3.0 includes breaking changes since 0.2.0. See the [type-safety and migration guide](docs/type-safety.md) for the new APIs. Use the matching `v0.3.0` Vite wrapper for typed lazy imports.

## Example

```purescript
module Example where

import Prelude

import Data.Tuple.Nested ((/\))
import Effect (Effect)
import Solid.Component as Component
import Solid.DOM.HTML as H
import Solid.Event as Event
import Solid.Reactivity (createMemo)
import Solid.Signal (createSignal, modify_)
import Solid.Web (mount)

counter :: Component.Component {}
counter = Component.scoped \_ -> do
  count /\ setCount <- createSignal 0
  doubled <- createMemo ((_ * 2) <$> count)
  pure $ H.div { class: "counter" }
    [ H.button { onClick: Event.handler \_ -> modify_ setCount (_ + 1), class: { big: (_ > 3) <$> count } } "+"
    , H.span {} (show <$> doubled)
    ]

main :: Effect Unit
main = mount (Component.element counter {})
```

## Modules

- **Reactivity:**
  - `Solid.Signal`, `Solid.Reactivity`;
  - `Solid.Setup` for components, `Solid.Owned` for scoped resources, `Solid.Event` for input and writes, `Solid.Scope` for managed subscriptions.
  - `Solid.Root`, `Solid.Lifecycle`, `Solid.Context`, `Solid.Utility` (`Solid.Owner` re-exports owner helpers from `Solid.Root`).
- **Async:**
  - `Solid.Async` for cancellable `Load` computations and `Solid.Control.await` for rendering an `Async` with a fallback.
  - `Solid.Codec`, `Solid.Boundary` and `Solid.Refined` for wire formats, storage and validated values.
  - `Solid.Action` (transactional mutations and optimistic values).
- **Stores:** `Solid.Store` (typed paths, pure updates, projections, `createSelector`) and `Solid.Collection` for keyed edits and collection revisions. `Solid.Revision` ties an individual snapshot to its entity type.
- **Views:**
  - `Solid.JSX`, `Solid.Component`;
  - `Solid.Component.JS` (use JavaScript Solid components);
  - `Solid.KeyedArray` for validated row identities.
  - `Solid.Control` (conditionals, `caseOn` for data types, lists, `loading`, `errored`, portals);
  - `Solid.DOM` (props records: `ref`, `class` toggles, `style`, `bindValue`, typed `aria-*` and `role`, `data-*`, `on:` events), `Solid.DOM.HTML`, `Solid.DOM.SVG`, `Solid.DOM.Aria`. The HTML and SVG modules are generated from `dom-indexed` by `npm run gen:dom`.
- **Rendering:** `Solid.Application` for shared SSR and hydration props, `Solid.Render` for request inputs and typed Boolean flags in `Application.component`, `Solid.Browser` for browser-only work, `Solid.Web` (`mount`, render, hydrate), `Solid.Web.SSR` (string, async and streamed server rendering), `Solid.Errors` (client and server error hooks, safe errors).
- **Routing and head tags:**
  - `Solid.Router` (`route @"/users/:id"` gives the component `params :: Accessor { id :: String }`, and `:id<int>` makes `id` an `Int`);
  - `Solid.Router.Path` (`href`, returning `SafeUrl` directly);
  - `Solid.Router.Search` (query params typed by a schema row);
  - `Solid.Router.Query` (cached data inside `Router.RouteSetup`);
  - `Solid.Router.Action` (mutations the router tracks: forms, submissions, revalidation and owner-scoped `onSubmit`/`onSettled` hooks);
  - `Solid.Meta`.
- **Testing:** `Solid.Testing` (mount into a DOM, settle, query, click, type, collect Solid's diagnostics).
- **Start mode:** `Solid.Start.ServerFunction`, `Solid.Start.Read`, `Solid.Start.Mutation`, `Solid.Start.UseServer`, `Solid.Start.RequestEvent`, `Solid.Start.Response` (status, headers, and the `Reply` of an action: redirect, reload, respond), `Solid.Start.Middleware`.

## Installing

```bash
spago install purs-solid
```

For a package set that predates the release, add `purs-solid: 0.3.0` under `workspace.extraPackages` in `spago.yaml`, then run the same command. If an integration needs the optional `Solid.Unsafe` escape hatches, add `purs-solid-unsafe` from the same tag under `workspace.extraPackages` (`git: https://github.com/arazorda/purs-solid.git`, `ref: "v0.3.0"`, `subdir: unsafe`).

Use Node.js 22.12 or later. Install the Solid 2 runtime and web renderer, 2.0.5 or later.

```bash
npm install solid-js@2 @solidjs/web@2
```

Install `sanitize-html` with `npm install sanitize-html` if using `Solid.Sanitize` for rich HTML. Plain text needs no extra package.

Install Router and Meta when using `Solid.Router` and `Solid.Meta`.

```bash
npm install @solidjs/router@2 @solidjs/meta@2
```

For compiled views, start mode, or the `purs-solid check --strict` CLI, install Vite, Solid's Vite plugin and the Git-hosted `purs-solid/vite` wrapper.

```bash
npm install --save-dev @solidjs/vite-plugin@3 vite@8 "git+https://github.com/arazorda/purs-solid.git#v0.3.0"
```

Commit `package-lock.json` and use `npm ci` for repeatable installs. Bundle development builds with the `development` export condition to get Solid's diagnostics.

## Start mode

Export an `app` component from the PureScript module `App` and run `spago build` before starting Vite. The wrapper takes Solid's Vite options and accepts PureScript module names for `start.app` and `start.middleware`. A middleware module exports `middleware :: MiddlewareFn`. The wrapper compiles eligible views to Solid templates. Set `compileViews: false` to render every view through the runtime.

```js
import { defineConfig } from "vite";
import solid from "purs-solid/vite";

export default defineConfig({ plugins: [solid({ start: true, ssr: true })] });
```

Write server functions in a module that re-exports `Solid.Start.UseServer`. The Vite wrapper keeps the implementation on the server. Define reads with `serverQuery` and writes with `serverMutation`. Both validate `Serializable` arguments and results.

```purescript
module App.Api (module Solid.Start.UseServer, greet) where

import Prelude
import Solid.Start.ServerFunction (ServerQuery, serverQuery)
import Solid.Start.UseServer (useServer)

greet :: ServerQuery String String
greet = serverQuery \name -> pure ("Hello, " <> name)
```

`Router.page` gives `useQuery` the router context it needs. A change to the route parameter updates the query. Hydration shares the server result.

```purescript
greeting :: Router.Page (name :: String)
greeting = Router.page \params -> do
  message <- useQuery Api.greet (_.name <$> params)
  pure $ Control.await (H.p {} "Loading…") message.data (H.h1 {})

hello :: Router.Route
hello = Router.route @"/hello/:name" greeting
```

For writes, `Mutation.view` requires all four states. Only a failed retryable write provides a retry handler. It keeps the original input and key.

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

For a versioned write, `save.submit (Mutation.edit original { name })` keeps the ID and revision from the original snapshot; use `Mutation.idempotentVersioned` to combine revision checks with idempotent retry deduplication. The database adapter must authorize the user and compare the revision atomically with the write.

Use `load` for an uncached read. Use `serverReply` with `serverAction` for redirects (`SafeUrl`) and response headers, and `Setup.onServer` (`ServerDecl`) for non-allocating response declarations in universal components. Run `purs-solid check --strict src` in CI to enforce safe imports and reviewed adapters. The [type-safety and migration guide](docs/type-safety.md) covers phases, codecs, retryable writes, revision conflicts and the strict dependency checker.

The example hosts enable `start.nodeServer` to generate a Node server. See [StartMode](examples/src/StartMode/Host) and [HackerNews](examples/src/HackerNews/Host).

## Examples

The `examples` workspace package holds:

- `Counter`, `TodoMVC`: client-side apps;
- `Hydration`: server rendering and hydration;
- `StartMode`: the smallest full-stack app;
- `HackerNews`: typed routes, cached server queries and streamed SSR;
- `Bench`: the rows benchmark.

```bash
npm run build:example:hackernews
```

```bash
PORT=3000 npm run start:example:hackernews
```

## Development

Requires Node.js 22.12+. PureScript, Spago and purs-tidy are pinned dev dependencies.

```bash
npm ci
npx playwright install chromium
```

```bash
npm run test:all
```

| Script | What it runs |
|---|---|
| `npm test` | client specs (happy-dom) and server specs on Solid's dev build with checks for unexpected warnings and errors |
| `npm run test:purescript:es` | the same specs compiled with `purs-backend-es` |
| `npm run test:browser-smoke` | Counter and TodoMVC in Chromium |
| `npm run test:hydration` | server render in Node, hydration in Chromium |
| `npm run test:start`, `npm run test:dev` | the start-mode example built with Vite, and under Vite dev with edits while it runs |
| `npm run test:vite` | the `purs-solid/vite` plugin's own logic |
| `npm run check:safe` | check application imports and registry declarations |
| `npm run test:types` | compiler examples and application import checks |
| `npm run test:compiled` | a fixture with every field kind, from purs and purs-backend-es output, through the runtime path and through compiled templates (`vite/compile.mjs`): the same server HTML, hydration that claims every element, and the same DOM after each interaction |
| `npm run test:apps:runtime` | the start-mode and dev suites with `compileViews: false` |
| `npm run build:site` | the landing page, guide and API reference (`site/`) into `site/dist`; its code samples are compiled regions of `site/src` |
| `npm run gen:dom` | regenerates `Solid.DOM.HTML`, `Solid.DOM.SVG` and `Solid.Internal.Names` |
| `npm run format`, `npm run format:check` | purs-tidy over the library, tests, examples and site |
| `npm run bench`, `npm run bench -- --compiled`, `npm run bench:reference` | the rows benchmark with the runtime renderer, compiled views, and plain Solid JSX |
| `npm run bench:jfb -- <dir>` | js-framework-benchmark for purs-solid, vanilla JS and Solid (see [Performance](#performance)) |

## Performance

### js-framework-benchmark

[The keyed rows example](examples/src/Bench/Rows.purs), built with the Vite plugin, runs in [krausest/js-framework-benchmark](https://github.com/krausest/js-framework-benchmark) at revision `0f4e789`, the revision [Effect UI's benchmark](https://github.com/Effect-TS/ui/blob/main/packages/ui/benchmark/js-framework-benchmark/README.md) uses. The results below used Solid 2.0.4 for purs-solid and the harness's `solid-next` entry, alongside vanilla JS and Solid 1.9.3.

Each cell is the median of two full runs (one in reverse order) with the harness defaults, on an Apple M4 Pro with headless Chromium 159. Script time is the JavaScript in each operation; total time runs from the click to the end of paint. `vs vanilla` is the geometric mean over the nine operations of each median divided by vanilla's.

| Script time (ms) | vanilla | purs-solid | Solid 2.0.4 | Solid 1.9.3 |
|---|---:|---:|---:|---:|
| create 1,000 rows | 1.6 | 3.0 | 2.9 | 2.6 |
| replace 1,000 rows | 3.3 | 5.5 | 5.0 | 4.9 |
| update every 10th row | 0.6 | 2.7 | 2.1 | 1.2 |
| select row | 0.3 | 1.0 | 1.1 | 0.9 |
| swap rows | 0.1 | 1.0 | 0.9 | 1.0 |
| remove row | 0.5 | 0.6 | 0.6 | 0.4 |
| create 10,000 rows | 14.4 | 27.1 | 24.5 | 22.5 |
| append 1,000 rows | 1.6 | 3.3 | 3.0 | 2.9 |
| clear 1,000 rows | 6.4 | 8.6 | 9.6 | 9.1 |
| **vs vanilla, script** | **1.00** | **2.41** | **2.27** | **1.96** |
| **vs vanilla, total** | **1.00** | **1.09** | **1.12** | **1.10** |

| Load and memory | vanilla | purs-solid | Solid 2.0.4 | Solid 1.9.3 |
|---|---:|---:|---:|---:|
| compressed size | 2.5 kB | 30.5 kB | 20.3 kB | 4.5 kB |
| first paint | 44.9 ms | 127 ms | 87.5 ms | 48.4 ms |
| memory after load | 0.5 MB | 0.8 MB | 0.7 MB | 0.6 MB |
| memory with 1,000 rows | 1.9 MB | 3.1 MB | 2.8 MB | 2.7 MB |

Effect UI publishes 4.12× vanilla script time for itself and 1.87× for Solid 1.9.3, measured on a different machine.

```bash
npm run bench:jfb -- ../js-framework-benchmark
```

The argument is where the harness is cloned. `FRAMEWORKS=vanillajs,purs-solid` runs only those entries, `EFFECT_UI=<path>` adds Effect UI built from a checkout of Effect-TS/ui, `REVERSE=1` runs the entries in reverse order, and further arguments go to the harness (`--count 3 --benchmark 01_ 07_`). [`summarize.mjs`](test/bench/js-framework-benchmark/summarize.mjs) pools result directories into these tables.

### Rows benchmark

`npm run bench` runs the same example and [its Solid JSX counterpart](test/bench/reference/rows.jsx) in headless Chromium, timing each operation from the click until Solid's updates have flushed. Medians of three runs per variant on the same machine:

| Operation | Solid JSX | purs-solid (Vite plugin) | purs-solid, runtime path |
|---|---|---|---|
| create 1k rows | 12.40 ms | 12.60 ms | 16.10 ms |
| replace 1k rows | 13.45 ms | 13.15 ms | 17.40 ms |
| update every 10th row | 2.55 ms | 2.65 ms | 2.80 ms |
| swap rows | 0.80 ms | 0.85 ms | 0.80 ms |
| create 10k rows | 133.20 ms | 135.70 ms | 176.90 ms |
| bundle (gzip) | 23.6 kB | 34.1 kB | 41.0 kB |

The Vite wrapper compiles eligible views into Solid templates. The runtime renderer clones templates as it creates views and took longer to create rows in this benchmark.
