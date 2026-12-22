module Site.App
  ( app
  ) where

import Prelude

import Effect (Effect)
import Site.Examples (examplePage, examplesPage)
import Site.Guide (guide)
import Site.Landing (landing)
import Site.View (pursuit, repo)
import Solid.DOM.HTML as H
import Solid.JSX (JSX, text)
import Solid.Router (Router, createRouter, href, route)

app :: Effect { router :: Router, shell :: JSX -> JSX }
app = { router: _, shell } <$> createRouter
  { scrollRestoration: true
  , routes:
      [ route @"/" \_ -> landing
      , route @"/docs" \_ -> guide
      , route @"/examples" \_ -> examplesPage
      , route @"/examples/:name" (examplePage <<< map _.name)
      ]
  }

shell :: JSX -> JSX
shell page = H.div { class: "page" }
  [ H.header { class: "top" }
      [ H.a { class: "brand", "aria-label": "purs-solid home", href: href @"/" {} }
          [ H.span { class: "mark" } "λ", H.span { class: "wordmark" } "purs-solid" ]
      , H.nav { "aria-label": "Main" }
          [ H.a { href: href @"/docs" {} } "Docs"
          , H.a { href: href @"/examples" {} } "Examples"
          , H.a { href: pursuit, rel: "external" } "API"
          , H.a { href: repo } "GitHub"
          ]
      ]
  , page
  , H.footer { class: "bottom" } [ text "purs-solid · ISC license · ", H.a { href: repo } "GitHub" ]
  ]
