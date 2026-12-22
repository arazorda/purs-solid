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

## Install

```bash
spago install purs-solid
npm install solid-js@2 @solidjs/web@2
```

`Solid.Router` also needs `@solidjs/router@2`, `Solid.Meta` needs `@solidjs/meta@2`, and `Solid.Sanitize` needs `sanitize-html@2`. Use Node.js 22.12 or later. Bundle development builds with the `development` export condition to get Solid's warnings.

## Modules

| | |
|---|---|
| State | `Solid.Signal`, `Solid.Reactivity`, `Solid.Store`, `Solid.Async`, `Solid.Action`, `Solid.Context`, `Solid.Setup` |
| Views | `Solid.Component`, `Solid.Control`, `Solid.JSX`, `Solid.DOM`, `Solid.DOM.HTML`, `Solid.DOM.SVG`, `Solid.Sanitize`, `Solid.Component.JS` |
| Rendering | `Solid.Web`, `Solid.Web.SSR`, `Solid.Meta` |
| Routing | `Solid.Router`, `Solid.Router.Query`, `Solid.Router.Action` |
| Start mode | `Solid.Start.ServerFunction`, `Solid.Start.UseServer`, `Solid.Start.RequestEvent`, `Solid.Start.Response`, `Solid.Start.Middleware` |

## Vite

The plugin compiles your elements to templates, splits `lazy` components and runs start mode. It needs Vite, Solid's plugin and this repository:

```bash
npm install --save-dev vite@8 @solidjs/vite-plugin@3 "git+https://github.com/arazorda/purs-solid.git#v0.4.0"
```

```js
import { defineConfig } from "vite";
import solid from "purs-solid/vite";

export default defineConfig({ plugins: [solid()] });
```

Pass `ssr: true` if the app hydrates, and build both the server and the browser with the plugin: they have to agree on the markup.

## Start mode

Solid's full-stack mode, with server functions and streamed rendering: `solid({ start: { app: "App", nodeServer: true }, ssr: true })`. The PureScript module `App` exports `app :: JSX`. Run `spago build` before Vite. [StartMode](examples/src/StartMode) is a small app, and [HackerNews](examples/src/HackerNews) a larger one.

## Performance

[The rows benchmark](examples/src/Bench/Rows.purs) next to [the same app in Solid JSX](test/bench/reference/rows.jsx), from click to flushed update in headless Chromium. Medians of three runs on an Apple M4 Pro.

| | purs-solid | Solid JSX |
|---|---:|---:|
| create 1,000 rows | 14.2 ms | 12.6 ms |
| replace 1,000 rows | 15.5 ms | 14.5 ms |
| append 1,000 rows | 14.6 ms | 13.4 ms |
| create 10,000 rows | 148 ms | 137 ms |
| update every 10th row | 3.2 ms | 3.0 ms |
| swap two rows | 1.0 ms | 1.1 ms |
| select a row | 0.4 ms | 0.1 ms |
| bundle, gzip | 35.6 kB | 23.2 kB |

These are with the Vite plugin, which compiles elements with Solid's own JSX compiler. Without it the same code works, but creating rows takes about 1.3 times as long.

## Development

```bash
npm ci
npx playwright install chromium
npm run test:all
```

`npm run test:site` builds and tests the site, `npm run bench` and `npm run bench:reference` run the benchmark, and `npm run gen:dom` regenerates the element modules.
