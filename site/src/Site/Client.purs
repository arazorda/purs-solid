module Site.Client
  ( main
  ) where

import Prelude

import Effect (Effect)
import Site.App (app)
import Solid.Router (routerView)
import Solid.Web (hydrateAt)

main :: Effect Unit
main = app >>= \{ router, shell } -> hydrateAt "app" (routerView router shell)
