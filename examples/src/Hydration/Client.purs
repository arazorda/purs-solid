module Examples.Hydration.Client
  ( main
  ) where

import Prelude

import Data.Argonaut.Parser (jsonParser)
import Data.Either (either)
import Effect.Exception (throw, throwException)
import Solid.Application as Application
import Web.DOM.Node (textContent)
import Web.DOM.Element as Element
import Effect (Effect)
import Examples.Hydration.App (app)
import Solid.Scope as Scope
import Solid.Web (requireElementById)
import Web.DOM.Element (setAttribute)

-- | Marks `#app` for the hydration test: `data-fetched` if the client fetched
-- | the greeting itself, `data-hydrated` once hydrated.
main :: Effect Unit
main = do
  root <- requireElementById "app" >>= either throwException pure
  script <- requireElementById "payload" >>= either throwException pure
  raw <- textContent (Element.toNode script) >>= either throw pure <<< jsonParser
  let client = app { onFetch: Scope.setDataAttribute "fetched" "" root }
  _ <- Application.hydrate client raw root >>= either throwException pure
  setAttribute "data-hydrated" "" root
