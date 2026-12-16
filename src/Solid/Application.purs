-- | One component and one props schema shared by the render and hydrate
-- | entry points. Transport the returned JSON separately from the HTML.
module Solid.Application
  ( Application
  , application
  , render
  , hydrate
  ) where

import Prelude

import Data.Argonaut.Core (Json)
import Data.Either (Either(..))
import Data.Symbol (class IsSymbol)
import Effect (Effect)
import Effect.Aff (Aff)
import Effect.Exception (Error, error)
import Solid.Codec (Codec, encode, decode, versioned)
import Solid.Component (Component, element)
import Solid.Web as Web
import Solid.Web.SSR as SSR
import Web.DOM.Element (Element)

data Application (name :: Symbol) props = Application (Codec props) (Component props)

type role Application nominal nominal

application :: forall @name props. IsSymbol name => Codec (Record props) -> Component (Record props) -> Application name (Record props)
application codec = Application (versioned @name codec)

render :: forall name props. Application name (Record props) -> Record props -> Aff (Either Error { html :: String, props :: Json })
render (Application codec component) props = do
  let raw = encode codec props
  case decode codec raw of
    Left err -> pure (Left (error err))
    Right decoded -> map (map (\html -> { html, props: raw })) (SSR.renderToStringAsync (element component decoded))

hydrate :: forall name props. Application name (Record props) -> Json -> Element -> Effect (Either Error (Effect Unit))
hydrate (Application codec component) raw node = case decode codec raw of
  Left err -> pure (Left (error err))
  Right props -> Web.hydrate (element component props) node
