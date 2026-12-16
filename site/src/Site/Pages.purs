module Site.Pages
  ( Snippets
  , header
  , footer
  , landing
  , docs
  ) where

import Prelude
import Solid.Refined (urlOrHash)

import Data.Array (concatMap)
import Site.Comparisons (compareCard, comparisons)
import Site.Demo (counter)
import Site.Toc (Section(..), sectionId, sectionTitle, sections, toc)
import Solid.Component as Component
import Solid.DOM.HTML as H
import Solid.JSX (JSX, fragment, text)
import Solid.Meta as Meta
import Solid.Router.Path (href)

-- | A sample's region name to its highlighted tokens (see `site/build.mjs`).
type Snippets = String -> Array { kind :: String, value :: String }

repo :: String
repo = "https://github.com/arazorda/purs-solid"

pursuit :: String
pursuit = "https://pursuit.purescript.org/packages/purescript-purs-solid"

sample :: Snippets -> String -> JSX
sample snippets name = H.pre { class: "code" } (H.code {} (map render (snippets name)))
  where
  render token
    | token.kind == "" = text token.value
    | otherwise = H.span { class: token.kind } token.value

plain :: String -> JSX
plain source = H.pre { class: "code" } (H.code {} source)

c :: String -> JSX
c = H.code {}

table :: Array String -> Array (Array JSX) -> JSX
table headers rows = H.div { class: "table-wrap" }
  ( H.table {}
      [ H.thead {} (H.tr {} (map (H.th {}) headers))
      , H.tbody {} (map (\cells -> H.tr {} (map (H.td {}) cells)) rows)
      ]
  )

header :: JSX
header = H.header { class: "top" }
  [ H.a { class: "brand", "aria-label": "purs-solid home", href: href @"/" {} } [ H.span { class: "mark" } "λ", H.span { class: "wordmark" } "purs-solid" ]
  , H.nav { "aria-label": "Main" }
      [ H.a { href: href @"/docs" {} } "Docs"
      , H.a { href: href @"/examples" {} } "Examples"
      , H.a { href: urlOrHash pursuit, rel: "external" } "API"
      , H.a { href: urlOrHash repo } "GitHub"
      ]
  ]

footer :: JSX
footer = H.footer { class: "bottom" }
  [ H.p {}
      [ text "purs-solid · ISC license · "
      , H.a { href: urlOrHash repo } "GitHub"
      , text " · "
      , H.a { href: urlOrHash pursuit, rel: "external" } "API on Pursuit"
      ]
  ]

landing :: Snippets -> JSX
landing snippets = fragment
  [ Meta.title "purs-solid: Solid 2 for PureScript"
  , Meta.meta { name: "description", content: "PureScript bindings for Solid 2, with types that reject incorrect code." }
  , H.main {}
      [ H.section { class: "hero" }
          [ H.p { class: "eyebrow" } "PureScript bindings for Solid 2"
          , H.h1 {} "Fine-grained reactivity, checked by the compiler."
          , H.p { class: "lead" }
              "Build Solid 2 apps in PureScript with signals, stores, server rendering and a typed router. Catch mistakes in reactive code before it runs."
          , H.div { class: "actions" }
              [ H.a { class: "button primary", href: href @"/docs" {} } "Read the docs"
              , H.a { class: "button", href: href @"/examples" {} } "Live examples"
              ]
          , H.div { class: "guide-links" }
              [ H.a { href: urlOrHash "/docs#type-safety" } "Type safety model"
              , H.a { href: urlOrHash "/docs#solid-differences" } "Compare with Solid + TS"
              ]
          ]
      , H.section { class: "demo" }
          [ H.div { class: "demo-code" } (sample snippets "counter")
          , H.div { class: "demo-live" }
              [ H.p { class: "caption" } "Try the counter"
              , H.div { id: "demo" } (Component.element counter {})
              , H.p { class: "demo-note" } "Rendered at build time and hydrated in your browser."
              ]
          ]
      , H.section { class: "features" }
          [ H.h2 {} "What the compiler catches"
          , H.div { class: "grid" } (feature snippets <$> features)
          ]
      , H.section { class: "closing" }
          [ H.h2 {} "Solid 2 underneath — stricter by design"
          , H.p {}
              "The Vite wrapper compiles eligible views into the same templates as Solid JSX, and the runtime renderer uses Solid's public primitives. Where Solid 2 allows flexible JS patterns with dev-mode diagnostics, purs-solid moves those rules into the type system:"
          , H.ul {}
              [ H.li {} [ H.strong {} "Compile-time phases: ", text "setup, scoped ownership, route setup, server declarations, effect apply/cleanup, async loaders and event writes are distinct types with no arbitrary ", c "liftEffect", text "." ]
              , H.li {} [ H.strong {} "Explicit readiness and ownership: ", text "async values stay ", c "Async a", text " until awaited, and rank-2 regions (", c "Component.scoped", text ", ", c "Root.withRoot", text ") stop memos and writers from escaping their owner." ]
              , H.li {} [ H.strong {} "Pure stores and validated boundaries: ", text "typed ", c "Store.Update", text " paths, duplicate-checked ", c "KeyedArray", text "s, ", c "SafeUrl", text ", ", c "TrustedHtml", text " and shared ", c "Codec", text " schemas." ]
              , H.li {} [ H.strong {} "Isolated escape hatches: ", text "untracked reads, raw roots, raw HTML and custom FFI live in optional ", c "purs-solid-unsafe", text ", enforced by ", c "purs-solid check --strict", text "." ]
              ]
          , H.div { class: "actions" }
              [ H.a { class: "button primary", href: href @"/docs" {} } "Get started"
              , H.a { class: "button", href: href @"/examples" {} } "Try live examples"
              , H.a { class: "button", href: urlOrHash "/docs#solid-differences" } "Compare with Solid 2 + TS"
              ]
          ]
      ]
  ]

type Feature = { title :: String, body :: String, snippet :: String }

features :: Array Feature
features =
  [ { title: "Props checked per element"
    , body: "Each field is checked against the element's attributes and events. Every attribute takes a value or an accessor."
    , snippet: "feature-props"
    }
  , { title: "Setup can't write"
    , body: "Components run in Setup. Scoped components also tie memos and subscriptions to their owner. Event handlers capture inputs before writing to signals."
    , snippet: "feature-setup"
    }
  , { title: "Async can't be read early"
    , body: "createAsync returns an Async. Use await to show a fallback until the value is ready."
    , snippet: "feature-async"
    }
  , { title: "Routes typed by their path"
    , body: "The path determines parameter types. Queries, navigation and search require route setup."
    , snippet: "feature-routes"
    }
  , { title: "Route queries need a router"
    , body: "Use a page to load data from reactive parameters. A plain component cannot start a cached route query."
    , snippet: "route-query"
    }
  , { title: "Edits keep their original identity"
    , body: "An edit carries the user ID and revision from the snapshot. Only fields on that profile can change."
    , snippet: "revision-edit"
    }
  , { title: "Typed render inputs"
    , body: "Declare feature flags once. Misspelled flags and reads outside application setup fail at compile time."
    , snippet: "application-flags"
    }
  , { title: "Retry only after failure"
    , body: "Handle all four mutation states. Only a failed, retryable write gives the view a retry handler."
    , snippet: "mutation-states"
    }
  , { title: "ARIA from the spec"
    , body: "aria-* attributes follow WAI-ARIA 1.2: booleans, numbers, and a type for each set of keywords."
    , snippet: "feature-aria"
    }
  , { title: "Server code stays on the server"
    , body: "In start mode a server module's functions never reach the browser, and what crosses the wire must be Serializable."
    , snippet: "server-function"
    }
  , { title: "Scoped lifetimes and detached roots"
    , body: "Rank-2 regions tie memos, writers and subscriptions to their owner. Returning a handle from Root.withRoot fails to compile."
    , snippet: "safety-root"
    }
  , { title: "Validated schemas and migrations"
    , body: "Derive codecs for records and ADTs with refined IDs, finite numbers and version tags. Invalid wire payloads fail at the boundary."
    , snippet: "safety-codec"
    }
  ]

feature :: Snippets -> Feature -> JSX
feature snippets { title, body, snippet } = H.article { class: "feature" }
  [ H.h3 {} title, H.p {} body, sample snippets snippet ]

type Guide = { modules :: Array String, content :: Array JSX }

docs :: Snippets -> JSX
docs snippets = fragment
  [ Meta.title "Docs · purs-solid"
  , Meta.meta { name: "description", content: "A guide to purs-solid: type safety, components, reactivity, stores, async, routing, SSR, start mode and differences from Solid 2." }
  , H.div { class: "docs" }
      [ H.nav { id: "toc", class: "toc", "aria-label": "Contents" } (Component.element toc {})
      , H.main {} ([ H.h1 { class: "guide-title" } "PureScript guide" ] <> concatMap section sections)
      ]
  ]
  where
  section current =
    let
      id = sectionId current
      { modules, content } = guide snippets current
    in
      [ H.section { id, class: "doc" } $
          [ H.h2 {} (H.a { href: urlOrHash ("#" <> id) } (sectionTitle current)) ] <> content <> api modules
      ]

  api [] = []
  api modules =
    [ H.p { class: "api" } $ [ text "API: " ] <> concatMap
        (\name -> [ H.a { href: urlOrHash (pursuit <> "/docs/" <> name), rel: "external" } (c name), text " " ])
        modules
    ]

guide :: Snippets -> Section -> Guide
guide snippets = case _ of
  Install ->
    { modules: []
    , content:
        [ plain "spago install purs-solid"
        , H.p {} [ text "For a package set that predates 0.3.1, add ", c "purs-solid: 0.3.1", text " under ", c "workspace.extraPackages", text " in ", c "spago.yaml", text ", then run the same command. If an integration needs ", c "Solid.Unsafe", text ", add ", c "purs-solid-unsafe", text " from tag ", c "v0.3.1", text " with ", c "subdir: unsafe", text "." ]
        , H.p {} "Use Node.js 22.12 or later. Install the Solid 2 runtime and web renderer, 2.0.5 or later."
        , plain "npm install solid-js@2 @solidjs/web@2"
        , H.p {} [ text "Install Router and Meta when using ", c "Solid.Router", text " and ", c "Solid.Meta", text "." ]
        , plain "npm install @solidjs/router@2 @solidjs/meta@2"
        , H.p {} [ text "For compiled views, start mode, or ", c "purs-solid check --strict", text ", install Vite, Solid's Vite plugin and the Git-hosted ", c "purs-solid/vite", text " wrapper." ]
        , plain ("npm install --save-dev @solidjs/vite-plugin@3 vite@8 \"git+" <> repo <> ".git#v0.3.1\"")
        , H.p {} [ text "Commit ", c "package-lock.json", text " and use ", c "npm ci", text " for repeatable installs." ]
        , H.p {} [ text "Bundle development builds with the ", c "development", text " export condition to get Solid's diagnostics." ]
        ]
    }
  TypeSafety ->
    { modules: [ "Solid.Setup", "Solid.Owned", "Solid.Root", "Solid.Codec", "Solid.Refined", "Solid.Boundary", "Solid.Sanitize", "Solid.Component.JS" ]
    , content:
        [ H.p {} [ text "Every operation in purs-solid runs in a capability-scoped phase. None of these phases expose a general ", c "MonadEffect", text " lift, and ", c "Load", text " also excludes ", c "MonadAff", text ". Writing a signal during render setup, registering an effect cleanup with a setter, or calling router hooks outside a route fails to compile." ]
        , H.h3 {} "Execution phases"
        , table
            [ "Where code runs", "Type", "Allowed capabilities" ]
            [ [ text "Component body", c "Setup", text "Create signals, refs and lifecycle callbacks; no signal writes" ]
            , [ text "Scoped component", c "Component.Owned s", text "Allocate memos, tasks and subscriptions tied to region s" ]
            , [ text "Detached root", c "Root.Region s", text "Create and consume sources and writers scoped to s" ]
            , [ text "Route or layout", c "Router.RouteSetup", text "Cached queries, search, navigation and owner-scoped action hooks" ]
            , [ text "Application view", c "Application.AppSetup flags", text "Read request snapshot inputs and declared Boolean feature flags" ]
            , [ text "Universal server hook", c "ServerDecl", text "Non-allocating status/header declarations via Setup.onServer" ]
            , [ text "Tracked computation", fragment [ c "Accessor a", text " / ", c "Async a" ], text "Read dependencies and derive values purely" ]
            , [ text "Effect apply step", c "Managed", text "Acquire resources, register cleanup and run Sink operations" ]
            , [ text "Browser mount", fragment [ c "Settled", text " / ", c "SettledFor s" ], text "Install timers, listeners, observers and initial state writes" ]
            , [ text "External sink / ref", c "Sink", text "DOM refs, logging, data attributes and trusted HTML sinks" ]
            , [ text "Teardown / onCleanup", c "Cleanup", text "Release resources or update bookkeeping refs; no signal writes" ]
            , [ text "Event write phase", c "Event", text "Write signals, navigate, dispatch tasks after capturing inputs" ]
            , [ text "Async loader", c "Load", text "Cancellable server reads and delays; inputs captured before load" ]
            , [ text "Server query", c "Read", text "Read-only fetches, parallel reads and typed request locals" ]
            , [ text "Optimistic mutation", c "Action", text "Transactional optimistic writes suspending only on Load" ]
            ]
        , H.h3 {} "Scoped ownership, detached roots and tasks"
        , H.p {} [ text "Use ", c "Component.scoped", text " and ", c "Solid.Owned", text " to keep signals, memos, tasks and subscriptions inside one component region. ", c "Event.createTask", text " ties async completions to the owner with a fixed concurrency policy (", c "Latest", text ", ", c "Queue", text " or ", c "Parallel", text "), while ", c "Event.sendDetached", text " explicitly opts into work that may outlive the mount without reactive write access." ]
        , sample snippets "safety-owned"
        , H.p {} [ text "For standalone reactive graphs, ", c "Root.withRoot", text " brackets a rank-2 ", c "Root.Region s", text " and disposes it on return, exception or cancellation. Returning a memo, writer or owner outside the region fails to type-check." ]
        , sample snippets "safety-root"
        , H.h3 {} "Validated boundaries, codecs and migrations"
        , H.p {} [ text "Data crossing wire, storage or DOM boundaries is checked once at entry. URL props (", c "href", text ", ", c "src", text ", ", c "action", text ", ", c "poster", text ") and redirects take ", c "SafeUrl", text " (", c "Router.href", text " and ", c "Refined.mailtoUrl", text " construct it directly). Raw HTML requires ", c "TrustedHtml", text " via ", c "Solid.Sanitize", text ". Conflicting element props such as ", c "bindValue", text " with ", c "value", text ", or ", c "innerHTML", text " with children, are rejected at compile time. ", c "Solid.Component.JS", text " validates JS interop callbacks with ", c "JS.callback", text " and ", c "JS.renderer", text "." ]
        , H.p {} [ c "Codec.derived", text " derives wire codecs for records and refined values, while ", c "Codec.derivedGeneric", text " handles ", c "Generic", text " ADTs. Automatic codecs reject raw ", c "Number", text ", ", c "Nullable", text " and ", c "Json", text ". Use ", c "Codec.versioned", text ", ", c "Codec.migrate", text " and ", c "Codec.migrateFrom", text " to evolve wire schemas safely, and ", c "Solid.Boundary", text " for JSON and browser storage." ]
        , sample snippets "safety-codec"
        , H.h3 {} "Static safety checker and escape hatches"
        , H.p {} [ text "Escape hatches (", c "untrack", text ", ", c "sample", text ", raw ", c "createRoot", text ", ", c "liftSetup", text ", ", c "trustHtml", text ", custom codecs and read adapters) are excluded from the core package and live in the optional ", c "purs-solid-unsafe", text " package (", c "Solid.Unsafe", text "). Run the static checker in CI after building with CoreFn:" ]
        , plain "spago build\npurs-solid check --strict src"
        , H.p {} [ text "Strict mode rejects direct ", c "Solid.Unsafe", text " or ", c "Solid.Internal.*", text " imports, unreviewed FFI, forged protected instances, duplicate ", c "Request.Registry", text " namespaces and unreviewed transitive dependencies. Reviewed interop adapters are pinned by SHA-256 in ", c "purs-solid.audit.json", text "." ]
        , H.p {} [ text "Types cannot verify server authorization, database atomicity, external HTTP semantics or foreign JS declarations — those remain the adapter's responsibility. Jump to ", H.a { href: urlOrHash "#solid-differences" } "Solid 2 + TS vs. purs-solid", text " for concrete failure examples of every guarantee, or read the full ", H.a { href: urlOrHash (repo <> "/blob/main/docs/type-safety.md") } "type-safety and migration guide", text " and ", H.a { href: urlOrHash (repo <> "/blob/main/docs/design.md") } "design notes", text "." ]
        ]
    }
  Components ->
    { modules: [ "Solid.Component", "Solid.DOM", "Solid.DOM.HTML", "Solid.DOM.SVG", "Solid.DOM.Aria", "Solid.JSX", "Solid.Refined", "Solid.Sanitize", "Solid.Component.JS" ]
    , content:
        [ H.p {} [ text "A ", c "Component", text " is a function from a props record to a view, built in ", c "Setup", text ". Elements take a record of props and their children; ", c "Component.element", text " renders a component with its props." ]
        , sample snippets "counter"
        , H.p {} [ text "Each field is checked against the element's row, so ", c "href", text " only type-checks on elements that have it. Conflicting props (", c "bindValue", text " with ", c "value", text " or ", c "onInput", text "; ", c "bindChecked", text " with ", c "checked", text " or ", c "onChange", text "; ", c "innerHTML", text " or ", c "children", text " in props) fail to compile. Attributes take a value or an ", c "Accessor", text "; event fields take a handler for the row's event type. Children are one element, text (a ", c "String", text " or an ", c "Accessor String", text "), or an array of elements; mix text into an array with ", c "text", text ". Void elements like ", c "H.img", text " take only the record." ]
        , sample snippets "elements"
        , H.p {} "Beyond the element's own attributes, a record can have:"
        , H.ul {}
            [ H.li {} [ c "ref", text ": gets the element once it's created, typed by the element." ]
            , H.li {} [ c "class", text ": a string, or a record of class toggles." ]
            , H.li {} [ c "style", text ": CSS text, or a record of properties." ]
            , H.li {} [ c "bindValue", text " / ", c "bindChecked", text " work with a two-way binding made by ", c "createBinding", text "." ]
            , H.li {} [ c "role", text " and the ", c "aria-*", text " attributes, typed by WAI-ARIA 1.2 (", c "Solid.DOM.Aria", text ")." ]
            , H.li {} [ c "data-*", text " attributes, case-sensitive ", c "on:name", text " listeners, and rich content via ", c "html (sanitize source)", text " as the entire child. Install sanitize-html to use Solid.Sanitize." ]
            ]
        , sample snippets "fields"
        , H.p {} [ text "SVG elements live in ", c "Solid.DOM.SVG", text ". URL fields take ", c "SafeUrl", text " (use ", c "Router.href", text ", ", c "Refined.safeUrl", text ", ", c "Refined.mailtoUrl", text " or ", c "Refined.urlOrHash", text "). Use ", c "customElement", text " for a hyphenated tag and ", c "customEvent", text " to decode its event detail." ]
        , sample snippets "svg"
        , sample snippets "custom-element"
        ]
    }
  Reactivity ->
    { modules: [ "Solid.Signal", "Solid.Reactivity", "Solid.Setup", "Solid.Owned", "Solid.Root", "Solid.Event", "Solid.Scope", "Solid.Lifecycle", "Solid.Context" ]
    , content:
        [ H.p {} [ text "Use ", c "Component.scoped", text " for memos and ", c "Component.setup", text " for shared setup inside it. Pass an ", c "Accessor", text " to keep values reactive. Use ", c "Event.handle", text " to capture committed inputs before writing, and ", c "Event.createTask", text " (", c "Latest", text ", ", c "Queue", text ", ", c "Parallel", text ") for owner-tied async events." ]
        , sample snippets "signals"
        , H.p {} [ text "An effect splits into a tracked computation and an untracked ", c "Managed", text " step. Install timers and listeners during ", c "onSettled", text ". Use ", c "Event.lift", text ", ", c "Scope.liftSettled", text " and ", c "Reactivity.liftTracked", text " to lift unscoped values into a component region, ", c "Setup.newRef", text " to create a ref and ", c "Scope.writeRef", text " to update it." ]
        ]
    }
  ControlFlow ->
    { modules: [ "Solid.Control" ]
    , content:
        [ H.p {} [ text "Control flow creates a view when its branch is shown. Validate IDs with ", c "Keyed.fromArray @\"id\"", text " and handle duplicate keys before passing the result to ", c "forEachBy", text ". Rows keep their views when they move." ]
        , sample snippets "control"
        , H.p {} [ c "caseOn", text " switches on a data type and rebuilds a branch only when the key changes, here the constructor." ]
        , sample snippets "case"
        ]
    }
  Stores ->
    { modules: [ "Solid.Store", "Solid.Collection", "Solid.KeyedArray", "Solid.Revision" ]
    , content:
        [ H.p {} [ text "Stores hold nested state. Updates are pure ", c "Update", text " values on typed paths, applied to Solid's draft; reads go through cursors, so each row only tracks the fields it shows." ]
        , sample snippets "store"
        , H.p {} [ text "Use ", c "Store.versionedCollection", text " for full server snapshots. A collection revision belongs to its row and key types. ", c "Store.applyChanges", text " checks for stale revisions and reused IDs at runtime." ]
        ]
    }
  Async ->
    { modules: [ "Solid.Async", "Solid.Action" ]
    , content:
        [ H.p {} [ c "createAsync", text " tracks its inputs and cancels superseded work. The ", c "Load", text " runs after the inputs are read. Render an ", c "Async", text " with ", c "Control.await", text " and a fallback, or use ", c "resolve", text " in Aff. Use ", c "errored", text " to catch failures." ]
        , sample snippets "async"
        , H.p {} [ text "Use ", c "Solid.Action", text " for transactional mutations. Make optimistic writes inside an ", c "Action", text " or an owner-scoped ", c "Router.Action.onSubmit", text " hook registered in ", c "RouteSetup", text "." ]
        ]
    }
  Router ->
    { modules: [ "Solid.Router", "Solid.Router.Path", "Solid.Router.Search", "Solid.Router.Query", "Solid.Router.Action" ]
    , content:
        [ H.p {} [ c "route @\"/users/:id<int>\"", text " gives its component ", c "params :: Accessor { id :: Int }", text ". Build links from the same pattern with ", c "href", text ", which returns ", c "SafeUrl", text " directly. The router handles plain anchors and marks exact pathname and query matches with ", c "aria-current=\"page\"", text ". A row type defines the search parameters." ]
        , sample snippets "router"
        , H.p {} [ c "Router.page", text " passes a reactive parameter record to a leaf page. The router runs its body in ", c "RouteSetup", text ". Queries, navigation, search and owner-scoped router action hooks (", c "onSubmit", text ", ", c "onSettled", text ") require this scope. Use ", c "Setup.shared", text " for ordinary setup inside a route." ]
        , sample snippets "route-query"
        , H.p {} [ c "Api.greet", text " is the server query in the Start mode section. Pass the loaded data into ordinary components. Use ", c "Router.branch", text " when a keyed child also needs route hooks." ]
        , H.p {} [ c "Solid.Router.Query", text " caches route data. ", c "Solid.Router.Action", text " supports forms, tracked submissions and revalidation. Router 2 deprecates ", c "useAction", text ". For programmatic mutations, use ", c "Mutation.useMutation", text " or ", c "Solid.Action", text "." ]
        ]
    }
  Ssr ->
    { modules: [ "Solid.Application", "Solid.Render", "Solid.Browser", "Solid.Codec", "Solid.Web", "Solid.Web.SSR", "Solid.Meta", "Solid.Errors" ]
    , content:
        [ H.p {} [ text "Render on the server with ", c "renderToString", text ", await server data with ", c "renderToStringAsync", text ", or stream with ", c "renderToReadableStream", text ". Hydrate the same view on the client. Views carry a rendering environment (", c "JSX", text " is ", c "View Universal", text "); use ", c "Component.browserComponent", text " / ", c "clientOnly", text " for browser-only views and ", c "Setup.onServer", text " (", c "ServerDecl", text ") for non-allocating response status or header declarations inside universal components." ]
        , sample snippets "ssr"
        , H.h3 {} "Share request inputs"
        , H.p {} [ c "Application.component", text " gives access to the request clock, locale, time zone, seed and typed flags. ", c "Render.flag", text " requires a Boolean field in the declared schema." ]
        , sample snippets "application-flags"
        , H.p {} [ text "Pass the same app to ", c "Application.render", text " and ", c "Application.hydrate", text ". Use ", c "Render.capture { premium: true }", text " with ", c "Application.renderWith", text " to override defaults per request. Embed the returned payload with ", c "Application.scriptData", text ". Keep secrets out of the snapshot. Nested components use ", c "Application.element", text " and share the validated snapshot." ]
        , H.p {} [ c "createAsync", text " loads in the browser by default. Supply ", c "ssr: serialized", text " or ", c "ssr: withCodec codec", text " to ", c "createAsyncWith", text " to send the server-loaded value to hydration. Use ", c "renderToStringWithHead", text " to collect ", c "Solid.Meta", text " tags when assembling the document yourself." ]
        ]
    }
  StartMode ->
    { modules: [ "Solid.Start.ServerFunction", "Solid.Start.Read", "Solid.Start.Mutation", "Solid.Revision", "Solid.Start.UseServer", "Solid.Start.RequestEvent", "Solid.Start.Response", "Solid.Start.Middleware" ]
    , content:
        [ H.p {} [ text "Export an ", c "app", text " component from module ", c "App", text " and run ", c "spago build", text " before starting Vite. The wrapper accepts PureScript module names for ", c "start.app", text " and ", c "start.middleware", text ". A middleware module exports ", c "middleware :: MiddlewareFn", text "." ]
        , plain "import { defineConfig } from \"vite\";\nimport solid from \"purs-solid/vite\";\n\nexport default defineConfig({ plugins: [solid({ start: true, ssr: true })] });"
        , H.p {} [ text "The wrapper compiles eligible views to Solid templates. Set ", c "compileViews: false", text " to use the runtime renderer for every view. Set ", c "start.nodeServer", text " to ", c "true", text " to generate a Node server." ]
        , H.p {} [ text "Re-export ", c "Solid.Start.UseServer", text " from a server module and define its functions with ", c "serverQuery", text " or ", c "serverMutation", text ". Use ", c "Serializable", text " arguments and results. Share request-scoped values between middleware and queries with a typed ", c "Request.Registry", text " namespace." ]
        , sample snippets "server-function"
        , H.p {} [ text "Inside a route, use ", c "useQuery Api.greet name", text " for a cached read or ", c "load Api.greet", text " for an uncached loader. Use ", c "useMutation", text " for writes. For redirects (", c "SafeUrl", text ") or response headers, wrap ", c "serverReply", text " with ", c "serverAction", text "." ]
        , H.h3 {} "Save an edit against its original revision"
        , H.p {} [ text "A query can return ", c "Read.snapshot userId version profile", text ". Keep that snapshot when editing starts. ", c "Mutation.edit", text " copies its ID and revision, checks the patch fields and rejects identity edits." ]
        , sample snippets "revision-edit"
        , H.p {} [ text "In an event, call ", c "save.submit (rename original name)", text ". On the server, ", c "Mutation.versioned", text " passes the ID, expected revision and change to an adapter. Verify authorization and compare the revision atomically with the database write. A conflict returns ", c "Left { currentRevision }", text "." ]
        , H.p {} "Pass the endpoint, original snapshot and draft accessor to the button. A conflict reaches the success branch because the server answered. A failed request reaches the failure branch."
        , sample snippets "revision-save"
        , H.h3 {} "Handle every mutation state"
        , H.p {} [ c "Mutation.view", text " requires all four branches. An ordinary write calls ", c "failed", text " with the error alone. A ", c "Mutation.Retryable", text " endpoint also supplies a click handler for that failed attempt." ]
        , sample snippets "mutation-states"
        , H.p {} [ c "Mutation.idempotent", text " takes an authentication action and a keyed write, and ", c "Mutation.idempotentVersioned", text " combines revision checking with idempotent retries. A retry reuses the input and key. The process cache retains successes for five minutes; persist the key and result with the write for durable retries across restarts or workers." ]
        ]
    }
  SolidDifferences ->
    { modules: []
    , content:
        [ H.p {} [ text "purs-solid targets Solid 2's public API and compiled template model, but it deliberately differs from JavaScript/TypeScript Solid wherever the type system can turn runtime conventions or dev warnings into compile-time guarantees. Every Solid 2 + TypeScript example below passes ", c "tsc --strict", text " cleanly and fails or misbehaves at runtime; every safe PureScript example is compiled by ", c "spago build", text " and audited by ", c "purs-solid check --strict", text "." ]
        , table
            [ "Area", "Plain Solid 2 (JS / TS)", "purs-solid" ]
            [ [ H.a { href: urlOrHash "#cmp-phases" } "Phases and effects", text "Signals can be written or read anywhere; invalid writes or feedback loops are caught by convention or dev diagnostics.", text "Separate Setup, Owned s, RouteSetup, AppSetup, ServerDecl, Managed, Settled, Sink, Cleanup, Event, Load, Read and Action phases prevent writes in setup, effects and cleanup." ]
            , [ H.a { href: urlOrHash "#cmp-ownership" } "Ownership and roots", text "createMemo, createEffect and createRoot return plain handles that can escape their owner.", text "Component.scoped (Owned s) and Root.withRoot (Region s) use rank-2 regions so memos, writers and owners cannot leak across scopes." ]
            , [ H.a { href: urlOrHash "#cmp-tasks" } "Async event tasks", text "Overlapping async handlers race in completion order and can write state after unmount.", text "Event.createTask (Latest / Queue / Parallel) binds completions to the owner and cancels superseded work; Event.sendDetached strips write access." ]
            , [ H.a { href: urlOrHash "#cmp-async" } "Async data & tracking", text "Async memos suspend implicitly when read anywhere; reads after await silently stop tracking.", text "createAsync returns Async a (must be awaited), captures dependencies before Load, and loadingOn statically rejects nested accessors." ]
            , [ H.a { href: urlOrHash "#cmp-router" } "Router & links", text "useNavigate / useSearchParams / query can be called outside a router; href strings drift.", text "Route hooks require RouteSetup (Routed); route and href parse path parameters and return SafeUrl." ]
            , [ H.a { href: urlOrHash "#cmp-server-rw" } "Server reads vs. writes", text "\"use server\" functions are arbitrary async code; cached queries can silently mutate state.", text "ServerQuery runs in Read (no MonadEffect) and cannot be mixed with ServerMutation in useQuery or load." ]
            , [ H.a { href: urlOrHash "#cmp-revisions" } "Snapshots & revisions", text "Entity IDs are plain numbers/strings; stale updates silently overwrite concurrent changes.", text "Mutation.edit derives ID and revision from a Snapshot, enforces phantom entity domains and forbids patching id/revision." ]
            , [ H.a { href: urlOrHash "#cmp-mutations" } "Mutation states & retry", text "Missing loading/error branches and retrying non-idempotent writes or changed inputs compile fine.", text "Mutation.view requires all 4 states; only Retryable mutations pass a retry handler, scoped to the current failed attempt." ]
            , [ H.a { href: urlOrHash "#cmp-collections" } "Stores & keyed lists", text "Mutable draft proxies inside setStore; duplicate keys in keyed lists corrupt reconciliation at runtime.", text "KeyedArray validates uniqueness once; Store.patch forbids key edits and phantom ID mismatches; versionedCollection checks CollectionRevision." ]
            , [ H.a { href: urlOrHash "#cmp-dom" } "DOM, URLs & HTML", text "Any string fits href/src/innerHTML; conflicting value and bind props or bad ARIA strings pass.", text "Per-element prop rows reject conflicting bindings; URL props require SafeUrl, rich HTML requires TrustedHtml, ARIA uses typed keywords." ]
            , [ H.a { href: urlOrHash "#cmp-codecs" } "Codecs & request locals", text "JSON.parse(...) as T trusts wire data; NaN turns into null; event.locals is untyped.", text "Codec.derived rejects raw Number/Nullable/Json; versioned migrations stay explicit; Request.Registry types middleware locals." ]
            , [ H.a { href: urlOrHash "#cmp-hydration" } "SSR, hydration & flags", text "Reading window, Date.now() or unshared flags during SSR causes runtime crashes or hydration skew.", text "Browser/Server/Universal views, Setup.onServer (ServerDecl), and Application snapshots + Boolean flag schemas keep both sides aligned." ]
            , [ H.a { href: urlOrHash "#cmp-unsafe" } "Escape hatches", text "untrack, innerHTML, as any and arbitrary JS live alongside normal APIs.", text "Isolated in optional purs-solid-unsafe (Solid.Unsafe) and enforced in CI via purs-solid check --strict and purs-solid.audit.json." ]
            ]
        , H.h3 {} "What purs-solid catches that Solid 2 + TypeScript misses"
        , H.p {} [ text "Each card below pairs an idiomatic Solid 2 + TypeScript snippet that compiles without error against the exact PureScript errors ", c "purs", text " emits and the safe ", c "purs-solid", text " equivalent. Every rejected expression is verified by ", H.a { href: urlOrHash (repo <> "/blob/main/test/types/run-types.mjs") } (c "test/types/run-types.mjs"), text "." ]
        , fragment (compareCard snippets <$> comparisons)
        , H.h3 {} "Intentionally omitted or replaced Solid APIs"
        , H.p {} "Some Solid 2 APIs are intentionally not bound because PureScript or safer abstractions replace them:"
        , H.ul {}
            [ H.li {} [ c "merge", text " / ", c "omit", text ": PureScript props are plain records rather than reactive getter proxies; reactive fields are explicit ", c "Accessor a", text " values." ]
            , H.li {} [ c "createTrackedEffect", text ": deprecated in Solid and mixes tracking with side effects; use split ", c "createEffect", text " or ", c "observeMemo", text "." ]
            , H.li {} [ c "createErrorBoundary", text ", ", c "createLoadingBoundary", text ", ", c "createRevealOrder", text ": covered by ", c "Solid.Control", text " (", c "errored", text ", ", c "await", text ", ", c "loading", text ")." ]
            , H.li {} [ c "storePath", text ": replaced by compile-time checked ", c "Solid.Store", text " paths." ]
            , H.li {} [ c "defineRoute(s)", text " / ", c "Router.paths", text ": replaced by type-level path parsing in ", c "Router.route @\"...\"", text " and ", c "Router.Path.href", text "." ]
            , H.li {} [ text "Internal, dev and legacy server exports (", c "enableExternalSource", text ", ", c "flatten", text ", ", c "getObserver", text ", ", c "$TRACK", text ", ", c "DEV", text ", ", c "\"hybrid\"", text " SSR, ", c "live", text " / ", c "GET", text ", serializer ", c "plugins", text "): excluded to keep the public surface safe and portable." ]
            ]
        , H.p {} [ text "See ", H.a { href: urlOrHash (repo <> "/blob/main/docs/vs-solid-typescript.md") } "docs/vs-solid-typescript.md", text " for the Markdown version and ", H.a { href: urlOrHash (repo <> "/blob/main/docs/design.md") } "docs/design.md", text " for the runtime architecture and FFI rules." ]
        ]
    }
  Testing ->
    { modules: [ "Solid.Testing" ]
    , content:
        [ H.p {} [ c "Solid.Testing", text " mounts views into a DOM (happy-dom works), waits for Solid to settle and collects Solid and ", c "purs-solid:feedback", text " diagnostics. It doesn't depend on a test framework." ]
        , sample snippets "testing"
        ]
    }
