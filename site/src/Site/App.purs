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
import Site.Examples (ExampleSlug(..), examplePage, examplesIndex)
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
          , Router.route @"/examples" \_ -> pure (examplesIndex snippets)
          , Router.route @"/examples/" \_ -> pure (examplesIndex snippets)
          , Router.route @"/examples/todo" \_ -> pure (examplePage snippets ExTodo)
          , Router.route @"/examples/todo/" \_ -> pure (examplePage snippets ExTodo)
          , Router.route @"/examples/async" \_ -> pure (examplePage snippets ExAsync)
          , Router.route @"/examples/async/" \_ -> pure (examplePage snippets ExAsync)
          , Router.route @"/examples/stores" \_ -> pure (examplePage snippets ExStores)
          , Router.route @"/examples/stores/" \_ -> pure (examplePage snippets ExStores)
          , Router.route @"/examples/projections" \_ -> pure (examplePage snippets ExProjections)
          , Router.route @"/examples/projections/" \_ -> pure (examplePage snippets ExProjections)
          , Router.route @"/examples/actions" \_ -> pure (examplePage snippets ExActions)
          , Router.route @"/examples/actions/" \_ -> pure (examplePage snippets ExActions)
          , Router.route @"/examples/sierpinski" \_ -> pure (examplePage snippets ExSierpinski)
          , Router.route @"/examples/sierpinski/" \_ -> pure (examplePage snippets ExSierpinski)
          ]
      }

shell :: JSX -> Router.RouteSetup JSX
shell children = pure $ H.div { class: "page" }
  [ header
  , children
  , footer
  ]
