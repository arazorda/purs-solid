module Site.App
  ( Token
  , SnippetEntry
  , SnippetMap
  , snippetsCodec
  , siteRouter
  , shell
  ) where

import Prelude

import Data.Array (find)
import Data.Maybe (maybe)
import Effect (Effect)
import Site.Pages (docs, footer, header, landing)
import Solid.Codec as Codec
import Solid.DOM.HTML as H
import Solid.JSX (JSX)
import Solid.Router as Router

type Token = { kind :: String, value :: String }

type SnippetEntry = { name :: String, tokens :: Array Token }

type SnippetMap = Array SnippetEntry

snippetsCodec :: Codec.Codec SnippetMap
snippetsCodec = Codec.derived

lookupSnippet :: SnippetMap -> String -> Array Token
lookupSnippet entries name = maybe [] _.tokens (find (\entry -> entry.name == name) entries)

siteRouter :: SnippetMap -> Effect Router.Router
siteRouter snippetMap =
  let
    snippets = lookupSnippet snippetMap
  in
    Router.createRouter
      { scrollRestoration: true
      , routes:
          [ Router.route @"/" \_ -> pure (landing snippets)
          , Router.route @"/docs" \_ -> pure (docs snippets)
          , Router.route @"/docs/" \_ -> pure (docs snippets)
          ]
      }

shell :: JSX -> Router.RouteSetup JSX
shell children = pure $ H.div { class: "page" }
  [ header
  , children
  , footer
  ]
