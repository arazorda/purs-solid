module Site.Landing
  ( landing
  ) where

import Prelude

import Site.Samples (counter)
import Site.View (page, prose, sample)
import Solid.DOM.HTML as H
import Solid.JSX (JSX)
import Solid.Router (href)

landing :: JSX
landing = page { path: "/", title: "Solid 2 for PureScript", description: "PureScript bindings for Solid 2, with types that reject incorrect code." } $ H.main {}
  [ H.section { class: "hero" }
      [ H.p { class: "eyebrow" } "PureScript bindings for Solid 2"
      , H.h1 {} "Fine-grained reactivity, checked by the compiler."
      , H.p { class: "lead" } "Signals, stores, server rendering and a typed router. The types reject the mistakes that Solid can only warn about."
      , H.div { class: "actions" }
          [ H.a { class: "button primary", href: href @"/docs" {} } "Read the docs"
          , H.a { class: "button", href: href @"/examples" {} } "Live examples"
          ]
      ]
  , H.section { class: "demo" }
      [ sample "counter"
      , H.div { class: "panel" } [ counter ]
      ]
  , H.section { class: "features" }
      [ H.h2 {} "What the compiler catches"
      , H.div { class: "grid" } (feature <$> features)
      , H.p {}
          [ prose "Also type errors: a plain string in `innerHTML`, an effect inside a memo, a list row that treats its item as fixed, and a value that can't be sent to the server. "
          , H.a { href: href @"/docs" {} <> "#what-the-compiler-catches" } "See everything it catches"
          ]
      ]
  ]
  where
  feature { title, body, name } = H.article { class: "panel" } [ H.h3 {} title, H.p {} [ prose body ], sample name ]

features :: Array { title :: String, body :: String, name :: String }
features =
  [ { title: "Props that an element doesn't have"
    , body: "Each prop is checked against its element. Any attribute takes a value or an accessor."
    , name: "props"
    }
  , { title: "Writes while rendering"
    , body: "A component's body runs in `Setup`, which can't write signals. Derived values are plain functions of accessors, which can't either."
    , name: "setup"
    }
  , { title: "Async values read too early"
    , body: "A loading value is an `Async`, not an `Accessor`. `await` turns one into the other behind a fallback."
    , name: "async"
    }
  , { title: "Links with missing params"
    , body: "A route's path declares its params, and `href` takes the same path."
    , name: "routes"
    }
  ]
