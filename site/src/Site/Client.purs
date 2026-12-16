-- | Hydrates the full prerendered router app on the client.
module Site.Client
  ( main
  ) where

import Prelude

import Data.Either (either)
import Effect (Effect)
import Effect.Exception (throw)
import Site.App (shell, siteRouter, snippetsCodec)
import Solid.Boundary as Boundary
import Solid.Router as Router
import Solid.Web as Web
import Web.DOM.Element as Element
import Web.DOM.Node as Node

main :: Effect Unit
main = do
  el <- Web.requireElementById "site-snippets" >>= either (throw <<< show) pure
  raw <- Node.textContent (Element.toNode el)
  snippetMap <- either throw pure (Boundary.parse snippetsCodec raw)
  router <- siteRouter snippetMap
  Web.hydrateAt "app" (Router.routerView router shell)
