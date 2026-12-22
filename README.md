# purs-solid

PureScript bindings for [Solid 2](https://github.com/solidjs/solid): fine-grained reactivity, server rendering and hydration, the router, head tags and start mode. The types reject mistakes that Solid can only warn about: writing a signal while rendering, reading an async value before it loads, or leaving a param out of a link.

[Guide and live examples](https://purs-solid.vercel.app/docs) · [API on Pursuit](https://pursuit.purescript.org/packages/purescript-purs-solid) · [Design](docs/design.md)

```purescript
module Main where

import Prelude

import Data.Tuple.Nested ((/\))
import Effect (Effect)
import Solid.Component (setup)
import Solid.DOM.HTML as H
import Solid.JSX (JSX)
import Solid.Signal (createSignal, modify)
import Solid.Web (mount)

counter :: JSX
counter = setup do
  count /\ setCount <- createSignal 0
  pure $ H.button
    { onClick: \_ -> modify setCount (_ + 1), class: { big: (_ > 3) <$> count } }
    (show <$> count)

main :: Effect Unit
main = mount counter
```

## What the compiler catches

Each of these is a type error, and each has [a test](test/types/run-types.mjs) that checks it. TypeScript catches some of them too, but not the ones about reactivity and async values.

| | Type errors |
|---|---|
| Async | showing a value that is still loading, or reading one in an event handler |
| Reactivity | reading an accessor once in a component's body, running an effect inside a memo, writing a signal while rendering, using a hook outside a component |
| Elements | a prop or event that the element doesn't have, a misspelt ARIA attribute, a handler that returns a request nobody starts |
| HTML | putting a plain string in `innerHTML`, `srcDoc` or a script, accepting HTML from the browser as trusted |
| Lists and stores | using a row's item as if it never changed, updating a field that isn't there or with another type |
| Routes | a link with a missing or unknown param, an optional param used as if it were always there |
| Server | using a function that writes as a cached query, sending a value that can't be encoded or would change on the way, calling a server function with another type |

At run time, `javascript:` URLs are dropped, server functions decode their argument before your code sees it, and cookies are `HttpOnly`, `Secure` and `SameSite=Lax` by default.

Some code steps around the types: `liftSetup`, `untrack`, `unsafeTrustedHtml`, `unsafeCoerce` and your own FFI. The [Vite plugin](#vite) fails the build if your app or a module it imports from your workspace uses any of them, or anything else called `unsafe…`. Once you have reviewed a module, list it: `solid({ strict: { allow: ["App.Db"] } })`. `strict: false` turns the check off. Packages you install aren't checked.

Nothing can check who may call a server function: do that inside it. `serverQuery` says that a function only reads, and it's up to you that it does.

## Install

```bash
spago install purs-solid
npm install solid-js@2 @solidjs/web@2
```

`Solid.Router` also needs `@solidjs/router@2`, `Solid.Meta` needs `@solidjs/meta@2`, and `Solid.Sanitize` needs `sanitize-html@2`, which stays out of the browser if you call `sanitize` in a server function. Use Node.js 22.12 or later. Bundle development builds with the `development` export condition to get Solid's warnings.

## Modules

| | |
|---|---|
| State | `Solid.Signal`, `Solid.Reactivity`, `Solid.Store`, `Solid.Async`, `Solid.Action`, `Solid.Context`, `Solid.Setup` |
| Views | `Solid.Component`, `Solid.Control`, `Solid.JSX`, `Solid.DOM`, `Solid.DOM.HTML`, `Solid.DOM.SVG`, `Solid.Sanitize`, `Solid.Component.JS` |
| Rendering | `Solid.Web`, `Solid.Web.SSR`, `Solid.Meta` |
| Routing | `Solid.Router`, `Solid.Router.Query`, `Solid.Router.Action` |
| Start mode | `Solid.Start.ServerFunction`, `Solid.Start.UseServer`, `Solid.Start.RequestEvent`, `Solid.Start.Response`, `Solid.Start.Middleware`, `Solid.Start.ServerRenderSetup` |
| Testing | `Solid.Test` |

## Vite

The plugin compiles your elements to templates, leaves unused code out of the bundle, splits `lazy` components and runs start mode. It needs Vite, Solid's plugin and this repository:

```bash
npm install --save-dev vite@8 @solidjs/vite-plugin@3 "git+https://github.com/arazorda/purs-solid.git#v0.4.0"
```

```js
import { defineConfig } from "vite";
import solid from "purs-solid/vite";

export default defineConfig({ plugins: [solid()] });
```

Run `vite` to develop. It compiles your PureScript when you save it, shows type errors in the browser, and replaces the components you edited while the rest of the page keeps its state. `spago` and `purs` have to be on the `PATH`, as they are in an npm script. Before `vite build`, run `spago build`.

Pass `ssr: true` if the app hydrates, and build both the server and the browser with the plugin: they have to agree on the markup.

## Start mode

Solid's full-stack mode, with server functions and streamed rendering: `solid({ start: { app: "App", nodeServer: true }, ssr: true })`. The PureScript module `App` exports `app :: JSX`. [StartMode](examples/src/StartMode) is a small app, and [HackerNews](examples/src/HackerNews) a larger one.

## Performance

[The rows benchmark](examples/src/Bench/Rows.purs) next to [the same app in Solid JSX](test/bench/reference/rows.jsx), from click to flushed update in headless Chromium. Medians of three runs on an Apple M4 Pro.

| | purs-solid | with `purs-backend-es` | Solid JSX |
|---|---:|---:|---:|
| create 1,000 rows | 14.4 ms | 13.7 ms | 13.1 ms |
| replace 1,000 rows | 15.3 ms | 15.2 ms | 15.4 ms |
| append 1,000 rows | 15.2 ms | 16.0 ms | 14.2 ms |
| create 10,000 rows | 146 ms | 144 ms | 139 ms |
| update every 10th row | 3.2 ms | 3.7 ms | 3.3 ms |
| swap two rows | 1.1 ms | 1.2 ms | 1.2 ms |
| select a row | 0.4 ms | 0.4 ms | 0.2 ms |
| bundle, gzip | 27.5 kB | 26.0 kB | 23.2 kB |

These are with the Vite plugin, which compiles elements with Solid's own JSX compiler and drops the PureScript that nothing uses. Without it the same code works, but creating rows takes about 1.3 times as long and the bundle is larger. [`purs-backend-es`](https://github.com/aristanetworks/purescript-backend-optimizer) makes the bundle a little smaller again, and the plugin finds its output by itself.

## Development

```bash
npm ci
npx playwright install chromium
npm run test:all
```

`npm run test:site` builds and tests the site, `npm run bench` and `npm run bench:reference` run the benchmark, and `npm run gen:dom` regenerates the element modules.
