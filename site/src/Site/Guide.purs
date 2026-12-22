module Site.Guide
  ( guide
  ) where

import Prelude

import Data.String (Pattern(..), Replacement(..), replaceAll, toLower)
import Data.Tuple.Nested (type (/\), (/\))
import Site.View (code, page, prose, pursuit, sample)
import Solid.DOM.HTML as H
import Solid.JSX (JSX, text)

guide :: JSX
guide = page { path: "/docs", title: "Docs", description: "A guide to purs-solid: components, reactivity, stores, async, routing, server rendering and start mode." } $ H.div { class: "docs" }
  [ H.nav { id: "toc", "aria-label": "Contents" } (sections <#> \{ title } -> H.a { href: "#" <> slug title, rel: "external" } title)
  , H.main {} ([ H.h1 {} "Guide" ] <> map section sections)
  ]
  where
  section { title, modules, body } = H.section { id: slug title } $ [ H.h2 {} title ] <> body <>
    [ H.p { class: "api" } (modules <#> \name -> H.a { href: pursuit <> "/docs/" <> name, rel: "external" } name) ]
  slug = toLower >>> replaceAll (Pattern " ") (Replacement "-")

type Section = { title :: String, modules :: Array String, body :: Array JSX }

p :: String -> JSX
p source = H.p {} [ prose source ]

item :: String /\ String -> JSX
item (title /\ source) = H.li {} [ H.strong {} (title <> ": "), prose source ]

sections :: Array Section
sections =
  [ { title: "Install"
    , modules: []
    , body:
        [ code $ text "spago install purs-solid\nnpm install solid-js@2 @solidjs/web@2"
        , p "`Solid.Router` also needs `@solidjs/router@2`, `Solid.Meta` needs `@solidjs/meta@2`, and `Solid.Sanitize` needs `sanitize-html@2`. Use Node.js 22.12 or later, and bundle development builds with the `development` export condition to get Solid's warnings."
        ]
    }
  , { title: "What the compiler catches"
    , modules: []
    , body:
        [ p "Each of these is a type error, and each has a test that checks it."
        , H.ul {} $ item <$>
            [ "Async" /\ "showing a value that is still loading, or reading one in an event handler."
            , "Reactivity" /\ "reading an accessor once in a component's body, running an effect inside a memo, writing a signal while rendering, using a hook outside a component."
            , "Elements" /\ "a prop or event that the element doesn't have, a misspelt ARIA attribute, a handler that returns a request nobody starts."
            , "HTML" /\ "putting a plain string in `innerHTML`, `srcDoc` or a script. `sanitize` makes HTML from users safe. Call it in a server function: the result can be sent to the browser, which then doesn't need the library that cleans it. The browser can't send trusted HTML back."
            , "Lists and stores" /\ "using a row's item as if it never changed, updating a field that isn't there or with another type."
            , "Routes" /\ "a link with a missing or unknown param, an optional param used as if it were always there."
            , "Server" /\ "using a function that writes as a cached query, sending a value that can't be encoded or would change on the way, calling a server function with another type."
            ]
        , p "At run time, `javascript:` URLs are dropped, server functions decode their argument before your code sees it, and cookies are `HttpOnly`, `Secure` and `SameSite=Lax` by default."
        , p "Some code steps around the types: `liftSetup`, `untrack`, `unsafeTrustedHtml`, `unsafeCoerce` and your own FFI. The Vite plugin fails the build if your app uses any of them, or anything else called `unsafe…`, except in the modules that you have reviewed and listed. `strict: false` turns the check off. Packages you install aren't checked."
        , code $ text "solid({ strict: { allow: [\"App.Db\"] } })"
        , p "Nothing can check who may call a server function: do that inside it. `serverQuery` says that a function only reads, and it's up to you that it does."
        ]
    }
  , { title: "Components"
    , modules: [ "Solid.Component", "Solid.JSX", "Solid.DOM", "Solid.DOM.HTML", "Solid.DOM.SVG", "Solid.Sanitize", "Solid.Component.JS" ]
    , body:
        [ p "An element takes a record of props and its children: text, or an array of elements. An attribute or text can be a value or an `Accessor`, and only the parts that read an accessor update."
        , sample "elements"
        , p "A component is a function from props to `JSX`. `component` gives it a body that runs once, in `Setup`, where it creates its signals and effects. `Solid.Component.JS` uses Solid components written in JavaScript."
        , sample "setup"
        ]
    }
  , { title: "Reactivity"
    , modules: [ "Solid.Signal", "Solid.Reactivity", "Solid.Setup", "Solid.Context" ]
    , body:
        [ p "`Accessor` is a monad: `map`, `apply` and `do` derive new values. A memo caches one. An effect reads in an `Accessor` and acts in an `Effect`, so it can't subscribe by accident."
        , sample "reactivity"
        ]
    }
  , { title: "Control flow"
    , modules: [ "Solid.Control" ]
    , body:
        [ p "A branch or a row exists while it's shown. `forEachBy` matches rows by key and gives each an accessor for its item, so a row survives a change to the item."
        , sample "control"
        ]
    }
  , { title: "Stores"
    , modules: [ "Solid.Store" ]
    , body:
        [ p "A store tracks nested state per field. `focus` narrows a store to a field, `value` reads it, and updates are values that combine with `<>`."
        , sample "store"
        ]
    }
  , { title: "Async data"
    , modules: [ "Solid.Async", "Solid.Action" ]
    , body:
        [ p "`createAsync` runs an `Aff` again when what it reads changes, and cancels the one before. After the first load, `await` keeps showing the current value while the next one loads; `isPending` says so."
        , sample "async"
        , p "An `Action` is a transaction. Its optimistic writes show at once and revert when it settles, whether or not it failed."
        , sample "action"
        ]
    }
  , { title: "Router"
    , modules: [ "Solid.Router", "Solid.Router.Query", "Solid.Router.Action", "Solid.Meta" ]
    , body:
        [ p "Routes and links share a path that is parsed at compile time. The router handles plain anchors."
        , sample "routes"
        , p "`Solid.Router.Query` caches data across routes, and `Solid.Router.Action` handles form submissions."
        ]
    }
  , { title: "Server rendering"
    , modules: [ "Solid.Web", "Solid.Web.SSR" ]
    , body:
        [ p "Render a view on the server, then hydrate the same view in the browser. Render with `renderToString`, `renderToStringAsync` or `renderToReadableStream`."
        , sample "ssr"
        , p "`createAsync` loads in the browser. To load on the server and send the value with the page, pass `ssr: serialized` to `createAsyncWith`."
        ]
    }
  , { title: "Vite"
    , modules: []
    , body:
        [ p "The Vite plugin compiles your elements with Solid's own JSX compiler, so rows are created about as fast as in Solid. Without it the same code works, only slower. If the app hydrates, pass `ssr: true` and build both the server and the browser with it."
        , code $ text "import { defineConfig } from \"vite\";\nimport solid from \"purs-solid/vite\";\n\nexport default defineConfig({ plugins: [solid()] });"
        , p "Run `vite` to develop. It compiles your PureScript when you save it, shows type errors in the browser, and replaces the components you edited while the rest of the page keeps its state. Before `vite build`, run `spago build`."
        ]
    }
  , { title: "Start mode"
    , modules: [ "Solid.Start.ServerFunction", "Solid.Start.UseServer", "Solid.Start.RequestEvent", "Solid.Start.Response", "Solid.Start.Middleware" ]
    , body:
        [ p "The Vite plugin builds a full-stack app from a PureScript module that exports `app :: JSX`."
        , code $ text "solid({ start: { app: \"App\" }, ssr: true })"
        , p "A `ServerFunction` runs on the server. Its module re-exports `Solid.Start.UseServer`, which keeps the code out of the browser. The argument is decoded before your code sees it, but anyone can call the function, so check permissions inside it."
        , sample "server"
        ]
    }
  ]
