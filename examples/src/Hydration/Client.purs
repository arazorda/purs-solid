module Examples.Hydration.Client
  ( main
  ) where

import Prelude

import Data.Foldable (for_)
import Effect (Effect)
import Examples.Hydration.App (app)
import Solid.Web (hydrate)
import Web.DOM.Element (setAttribute)
import Web.DOM.NonElementParentNode (getElementById)
import Web.HTML (window)
import Web.HTML.HTMLDocument (toNonElementParentNode)
import Web.HTML.Window (document)

-- | Marks `#app` for the test: `data-fetched` if the browser loaded the
-- | greeting itself, and `data-hydrated` once it's done.
main :: Effect Unit
main = do
  found <- window >>= document >>= getElementById "app" <<< toNonElementParentNode
  for_ found \root -> do
    _ <- hydrate (app { onFetch: setAttribute "data-fetched" "" root }) root
    setAttribute "data-hydrated" "" root
