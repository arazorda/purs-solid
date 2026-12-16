module Examples.Hydration.Client
  ( main
  ) where

import Prelude

import Data.Foldable (for_)
import Effect (Effect)
import Examples.Hydration.App (app)
import Solid.Scope as Scope
import Solid.Web (hydrateAt, requireElementById)
import Web.DOM.Element (setAttribute)

-- | Marks `#app` for the hydration test: `data-fetched` if the client fetched
-- | the greeting itself, `data-hydrated` once hydrated.
main :: Effect Unit
main = do
  root <- requireElementById "app"
  hydrateAt "app" (app { onFetch: for_ root (Scope.setAttribute "data-fetched" "") })
  for_ root (setAttribute "data-hydrated" "")
