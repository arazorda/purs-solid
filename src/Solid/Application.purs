-- | One named application, schema version and deployment build. Hydration
-- | validates the complete snapshot before it may claim any server nodes.
module Solid.Application
  ( Application
  , application
  , render
  , renderWith
  , inspect
  , hydrate
  , scriptData
  ) where

import Prelude
import Data.Argonaut.Core (Json, stringify)
import Data.Argonaut.Parser (jsonParser)
import Data.Either (Either(..))
import Data.Symbol (class IsSymbol)
import Effect (Effect)
import Effect.Aff (Aff)
import Effect.Class (liftEffect)
import Effect.Exception (Error, error)
import Solid.Codec as Codec
import Solid.Component (Component, element)
import Solid.Context (provide)
import Solid.Internal.Render (Inputs, valid, context, capture)
import Solid.Web as Web
import Solid.Web.SSR as SSR
import Web.DOM.Element (Element)

type Payload props = { build :: String, inputs :: Inputs, props :: props }
data Application (name :: Symbol) (version :: Symbol) props =
  Application String (Codec.Codec (Payload props)) (Component props)

type role Application nominal nominal nominal

application
  :: forall @name @version props
   . IsSymbol name
  => IsSymbol version
  => String
  -> Codec.Codec (Record props)
  -> Component (Record props)
  -> Application name version (Record props)
application build props = Application build
  (Codec.versioned @name (Codec.versioned @version (Codec.record { build: Codec.string, inputs: Codec.derived, props })))

inspect :: forall name version props. Application name version props -> Json -> Either String (Payload props)
inspect (Application build codec _) raw = do
  payload <- Codec.decode codec raw
  if build == "" || payload.build /= build then Left "Application build mismatch"
  else if not (valid payload.inputs) then Left "Invalid render inputs"
  else Right payload

type Page = { html :: String, props :: Json }

render :: forall name version props. Application name version (Record props) -> Record props -> Aff (Either Error Page)
render app props = liftEffect capture >>= \inputs -> renderWith inputs app props

renderWith :: forall name version props. Inputs -> Application name version (Record props) -> Record props -> Aff (Either Error Page)
renderWith inputs app@(Application build codec component) props = do
  let raw = Codec.encode codec { build, inputs, props }
  case jsonParser (stringify raw) >>= inspect app of
    Left err -> pure (Left (error err))
    Right decoded | stringify (Codec.encode codec decoded) /= stringify raw ->
      pure (Left (error "Unstable application codec round trip"))
    Right decoded -> do
      let view = provide context decoded.inputs (pure (element component decoded.props))
      map (map (\html -> { html, props: raw })) (SSR.renderToStringAsync view)

hydrate :: forall name version props. Application name version (Record props) -> Json -> Element -> Effect (Either Error (Effect Unit))
hydrate app@(Application _ _ component) raw node = case inspect app raw of
  Left err -> pure (Left (error err))
  Right payload -> Web.hydrate (provide context payload.inputs (pure (element component payload.props))) node

-- | Text for a script element with type application/json.
foreign import scriptData :: Json -> String
