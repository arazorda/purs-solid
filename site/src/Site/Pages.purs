module Site.Pages
  ( Snippets
  , landing
  , docs
  ) where

import Prelude
import Solid.Refined (urlOrHash)

import Data.Array (concatMap)
import Site.Toc (Section(..), sectionId, sectionTitle, sections)
import Solid.DOM (Html)
import Solid.DOM.HTML as H
import Solid.JSX (JSX, text)

-- | A sample's region name to its highlighted tokens (see `site/build.mjs`).
type Snippets = String -> Array { kind :: String, value :: String }

repo :: String
repo = "https://github.com/arazorda/purs-solid"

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

header :: String -> JSX
header root = H.header { class: "top" }
  [ H.a { class: "brand", href: urlOrHash (root <> "./") } [ H.span { class: "mark" } "λ", text "purs-solid" ]
  , H.nav {}
      [ H.a { href: urlOrHash (root <> "docs/") } "Docs"
      , H.a { href: urlOrHash (root <> "api/") } "API"
      , H.a { href: urlOrHash repo } "GitHub"
      ]
  ]

footer :: String -> JSX
footer root = H.footer { class: "bottom" }
  [ H.p {}
      [ text "purs-solid · ISC license · "
      , H.a { href: urlOrHash repo } "GitHub"
      , text " · "
      , H.a { href: urlOrHash (root <> "api/") } "API reference"
      ]
  ]

landing :: Snippets -> Html -> JSX
landing snippets demo = H.div { class: "page" }
  [ header ""
  , H.main {}
      [ H.section { class: "hero" }
          [ H.p { class: "eyebrow" } "PureScript bindings for Solid 2"
          , H.h1 {} "Fine-grained reactivity, checked by the compiler."
          , H.p { class: "lead" }
              "Signals, stores, async data, server rendering and hydration, a typed router and start mode, through Solid's public API. The types reject code that would misbehave at runtime."
          , H.div { class: "actions" }
              [ H.a { class: "button primary", href: urlOrHash "docs/" } "Read the docs"
              , H.a { class: "button", href: urlOrHash repo } "View on GitHub"
              ]
          ]
      , H.section { class: "demo" }
          [ H.div { class: "demo-code" } (sample snippets "counter")
          , H.div { class: "demo-live" }
              [ H.p { class: "caption" } "Rendered at build time, hydrated in your browser:"
              , H.div { id: "demo" } demo
              ]
          ]
      , H.section { class: "features" }
          [ H.h2 {} "What the compiler catches"
          , H.div { class: "grid" } (feature snippets <$> features)
          ]
      , H.section { class: "closing" }
          [ H.h2 {} "Solid underneath"
          , H.p {}
              "The Vite wrapper compiles eligible views into the same templates as Solid JSX. The runtime renderer clones templates and applies props when it creates the view."
          , H.a { class: "button primary", href: urlOrHash "docs/" } "Get started"
          ]
      ]
  , footer ""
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
  ]

feature :: Snippets -> Feature -> JSX
feature snippets { title, body, snippet } = H.article { class: "feature" }
  [ H.h3 {} title, H.p {} body, sample snippets snippet ]

type Guide = { modules :: Array String, content :: Array JSX }

docs :: Snippets -> Html -> JSX
docs snippets contents = H.div { class: "page" }
  [ header "../"
  , H.div { class: "docs" }
      [ H.nav { id: "toc", class: "toc", "aria-label": "Contents" } contents
      , H.main {} (concatMap section sections)
      ]
  , footer "../"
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
        (\name -> [ H.a { href: urlOrHash ("../api/" <> name <> ".html") } (c name), text " " ])
        modules
    ]

guide :: Snippets -> Section -> Guide
guide snippets = case _ of
  Install ->
    { modules: []
    , content:
        [ H.p {} [ text "This guide covers breaking changes since 0.2.0. Pin the bindings and Vite wrapper to the same Git revision. Add this entry under ", c "workspace.extraPackages", text " in ", c "spago.yaml", text "." ]
        , sample snippets "install-package"
        , plain "spago install purs-solid"
        , H.p {} "Use Node.js 22.12 or later. Install the Solid 2 runtime and web renderer, 2.0.5 or later."
        , plain "npm install solid-js@2 @solidjs/web@2"
        , H.p {} [ text "Install Router and Meta when using ", c "Solid.Router", text " and ", c "Solid.Meta", text "." ]
        , plain "npm install @solidjs/router@2 @solidjs/meta@2"
        , H.p {} [ text "For compiled views or start mode, install Vite, Solid's Vite plugin and the Git-hosted ", c "purs-solid/vite", text " wrapper." ]
        , sample snippets "install-vite"
        , H.p {} [ text "Commit ", c "package-lock.json", text " and use ", c "npm ci", text " for repeatable installs." ]
        , H.p {} [ text "Bundle development builds with the ", c "development", text " export condition to get Solid's diagnostics." ]
        ]
    }
  Components ->
    { modules: [ "Solid.Component", "Solid.DOM", "Solid.DOM.HTML", "Solid.DOM.SVG", "Solid.DOM.Aria", "Solid.JSX" ]
    , content:
        [ H.p {} [ text "A ", c "Component", text " is a function from a props record to a view, built in ", c "Setup", text ". Elements take a record of props and their children; ", c "Component.element", text " renders a component with its props." ]
        , sample snippets "counter"
        , H.p {} [ text "Each field is checked against the element's row, so ", c "href", text " only type-checks on elements that have it. Attributes take a value or an ", c "Accessor", text "; event fields take a handler for the row's event type. Children are one element, text (a ", c "String", text " or an ", c "Accessor String", text "), or an array of elements; mix text into an array with ", c "text", text ". Void elements like ", c "H.img", text " take only the record." ]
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
        , H.p {} [ text "SVG elements live in ", c "Solid.DOM.SVG", text ". URL fields take ", c "SafeUrl", text ". Use ", c "customElement", text " for a hyphenated tag and ", c "customEvent", text " to decode its event detail." ]
        , sample snippets "svg"
        , sample snippets "custom-element"
        ]
    }
  Reactivity ->
    { modules: [ "Solid.Signal", "Solid.Reactivity", "Solid.Setup", "Solid.Owned", "Solid.Event", "Solid.Scope", "Solid.Lifecycle", "Solid.Context" ]
    , content:
        [ H.p {} [ text "Use ", c "Component.scoped", text " for memos and ", c "Component.setup", text " for shared setup inside it. Pass an ", c "Accessor", text " to keep values reactive. Use ", c "Event.handle", text " to capture committed inputs before writing." ]
        , sample snippets "signals"
        , H.p {} [ text "An effect splits into a tracked computation and an untracked ", c "Managed", text " step. Install timers and listeners during ", c "onSettled", text ". Use ", c "Setup.newRef", text " to create a ref and ", c "Scope.writeRef", text " to update it." ]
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
        , H.p {} [ text "Use ", c "Solid.Action", text " for transactional mutations. Make optimistic writes inside an ", c "Action", text " or a router action's ", c "onSubmit", text " hook." ]
        ]
    }
  Router ->
    { modules: [ "Solid.Router", "Solid.Router.Path", "Solid.Router.Search", "Solid.Router.Query", "Solid.Router.Action" ]
    , content:
        [ H.p {} [ c "route @\"/users/:id<int>\"", text " gives its component ", c "params :: Accessor { id :: Int }", text ". Build links from the same pattern with ", c "href", text ". The router handles plain anchors and marks exact pathname and query matches with ", c "aria-current=\"page\"", text ". A row type defines the search parameters." ]
        , sample snippets "router"
        , H.p {} [ c "Router.page", text " passes a reactive parameter record to a leaf page. The router runs its body in ", c "RouteSetup", text ". Queries, navigation, search and router action hooks require this scope. Use ", c "Setup.shared", text " for ordinary setup inside a route." ]
        , sample snippets "route-query"
        , H.p {} [ c "Api.greet", text " is the server query in the Start mode section. Pass the loaded data into ordinary components. Use ", c "Router.branch", text " when a keyed child also needs route hooks." ]
        , H.p {} [ c "Solid.Router.Query", text " caches route data. ", c "Solid.Router.Action", text " supports forms, tracked submissions and revalidation. Router 2 deprecates ", c "useAction", text ". For programmatic mutations, use ", c "Mutation.useMutation", text " or ", c "Solid.Action", text "." ]
        ]
    }
  Ssr ->
    { modules: [ "Solid.Application", "Solid.Render", "Solid.Browser", "Solid.Codec", "Solid.Web", "Solid.Web.SSR", "Solid.Meta", "Solid.Errors" ]
    , content:
        [ H.p {} [ text "Render on the server with ", c "renderToString", text ", await server data with ", c "renderToStringAsync", text ", or stream with ", c "renderToReadableStream", text ". Hydrate the same view on the client." ]
        , sample snippets "ssr"
        , H.h3 {} "Share request inputs"
        , H.p {} [ c "Application.component", text " gives access to the request clock, locale, time zone, seed and typed flags. ", c "Render.flag", text " requires a Boolean field in the declared schema." ]
        , sample snippets "application-flags"
        , H.p {} [ text "Pass the same app to ", c "Application.render", text " and ", c "Application.hydrate", text ". Use ", c "Render.capture { premium: true }", text " with ", c "Application.renderWith", text " to override defaults per request. Embed the returned payload with ", c "Application.scriptData", text ". Keep secrets out of these inputs. Nested components use ", c "Application.element", text " and share the validated snapshot." ]
        , H.p {} [ c "createAsync", text " loads in the browser by default. Supply ", c "ssr: serialized", text " or ", c "ssr: withCodec codec", text " to ", c "createAsyncWith", text " to send the server-loaded value to hydration. Use ", c "renderToStringWithHead", text " to collect ", c "Solid.Meta", text " tags when assembling the document yourself." ]
        ]
    }
  StartMode ->
    { modules: [ "Solid.Start.ServerFunction", "Solid.Start.Read", "Solid.Start.Mutation", "Solid.Revision", "Solid.Start.UseServer", "Solid.Start.RequestEvent", "Solid.Start.Response", "Solid.Start.Middleware" ]
    , content:
        [ H.p {} [ text "Export an ", c "app", text " component from module ", c "App", text " and run ", c "spago build", text " before starting Vite. The wrapper accepts PureScript module names for ", c "start.app", text " and ", c "start.middleware", text ". A middleware module exports ", c "middleware :: MiddlewareFn", text "." ]
        , plain "import { defineConfig } from \"vite\";\nimport solid from \"purs-solid/vite\";\n\nexport default defineConfig({ plugins: [solid({ start: true, ssr: true })] });"
        , H.p {} [ text "The wrapper compiles eligible views to Solid templates. Set ", c "compileViews: false", text " to use the runtime renderer for every view. Set ", c "start.nodeServer", text " to ", c "true", text " to generate a Node server." ]
        , H.p {} [ text "Re-export ", c "Solid.Start.UseServer", text " from a server module and define its functions with ", c "serverQuery", text " or ", c "serverMutation", text ". Use ", c "Serializable", text " arguments and results." ]
        , sample snippets "server-function"
        , H.p {} [ text "Inside a route, use ", c "useQuery Api.greet name", text " for a cached read or ", c "load Api.greet", text " for an uncached loader. Use ", c "useMutation", text " for writes. For redirects or response headers, wrap ", c "serverReply", text " with ", c "serverAction", text "." ]
        , H.h3 {} "Save an edit against its original revision"
        , H.p {} [ text "A query can return ", c "Read.snapshot userId version profile", text ". Keep that snapshot when editing starts. ", c "Mutation.edit", text " copies its ID and revision, checks the patch fields and rejects identity edits." ]
        , sample snippets "revision-edit"
        , H.p {} [ text "In an event, call ", c "save.submit (rename original name)", text ". On the server, ", c "Mutation.versioned", text " passes the ID, expected revision and change to an adapter. Verify authorization and compare the revision atomically with the database write. A conflict returns ", c "Left { currentRevision }", text "." ]
        , H.p {} "Pass the endpoint, original snapshot and draft accessor to the button. A conflict reaches the success branch because the server answered. A failed request reaches the failure branch."
        , sample snippets "revision-save"
        , H.h3 {} "Handle every mutation state"
        , H.p {} [ c "Mutation.view", text " requires all four branches. An ordinary write calls ", c "failed", text " with the error alone. A ", c "Mutation.Retryable", text " endpoint also supplies a click handler for that failed attempt." ]
        , sample snippets "mutation-states"
        , H.p {} [ c "Mutation.idempotent", text " takes an authentication action and a keyed write. A retry reuses the input and key. The process cache retains successes for five minutes. Persist the key and result with the write for durable retries." ]
        ]
    }
  Testing ->
    { modules: [ "Solid.Testing" ]
    , content:
        [ H.p {} [ c "Solid.Testing", text " mounts views into a DOM (happy-dom works) and waits for Solid to settle. It doesn't depend on a test framework." ]
        , sample snippets "testing"
        ]
    }
