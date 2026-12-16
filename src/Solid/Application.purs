-- | One named application, schema version and deployment build. Hydration
-- | validates the complete snapshot before it may claim any server nodes.
module Solid.Application
  ( Application
  , Component
  , component
  , element
  , module Exports
  , class Flags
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
import Prim.RowList as RL
import Solid.Component as UI
import Solid.Internal.Render (AppSetup, Inputs, valid, capture, run, inputs)
import Solid.Internal.Render (AppSetup, setup) as Exports
import Solid.Internal.Serializable (class Serializable)
import Solid.JSX (JSX)
import Solid.Web as Web
import Solid.Web.SSR as SSR
import Web.DOM.Element (Element)

class Flags (fields :: RL.RowList Type)

instance Flags RL.Nil
instance Flags rest => Flags (RL.Cons name Boolean rest)

newtype Component flags props = Component (Inputs flags -> UI.Component props)

type role Component nominal nominal

component :: forall flags props. (Record props -> AppSetup flags JSX) -> Component flags (Record props)
component renderBody = Component \snapshot -> UI.component (run snapshot <<< renderBody)

-- | A child receives the same inputs, including the same flag schema.
element :: forall flags props. Component flags (Record props) -> Record props -> AppSetup flags JSX
element (Component child) props = inputs <#> \snapshot -> UI.element (child snapshot) props

type Payload flags props = { build :: String, inputs :: Inputs flags, props :: props }
data Application (name :: Symbol) (version :: Symbol) flags props =
  Application String (Record flags) (Codec.Codec (Payload flags props)) (Component flags props)

type role Application nominal nominal nominal nominal

-- | Supply a deployment build, a record of Boolean flag defaults and the props
-- | codec. Share this declaration between the server and browser entry points.
application
  :: forall @name @version flags fields props
   . IsSymbol name
  => IsSymbol version
  => RL.RowToList flags fields
  => Flags fields
  => Serializable (Record flags)
  => String
  -> Record flags
  -> Codec.Codec (Record props)
  -> Component flags (Record props)
  -> Application name version flags (Record props)
application build defaults props = Application build defaults
  (Codec.versioned @name (Codec.versioned @version (Codec.record { build: Codec.string, inputs: Codec.derived, props })))

inspect :: forall name version flags props. Application name version flags props -> Json -> Either String (Payload flags props)
inspect (Application build _ codec _) raw = do
  payload <- Codec.decode codec raw
  if build == "" || payload.build /= build then Left "Application build mismatch"
  else if not (valid payload.inputs) then Left "Invalid render inputs"
  else Right payload

type Page = { html :: String, props :: Json }

render :: forall name version flags props. Application name version flags (Record props) -> Record props -> Aff (Either Error Page)
render app@(Application _ defaults _ _) props = liftEffect (capture defaults) >>= \inputs -> renderWith inputs app props

renderWith :: forall name version flags props. Inputs flags -> Application name version flags (Record props) -> Record props -> Aff (Either Error Page)
renderWith inputs app@(Application build _ codec (Component root)) props = do
  let
    raw = Codec.encode codec { build, inputs, props }
    encodedText = stringify raw
  case jsonParser encodedText >>= inspect app of
    Left err -> pure (Left (error err))
    Right decoded | stringify (Codec.encode codec decoded) /= encodedText ->
      pure (Left (error "Unstable application codec round trip"))
    Right decoded -> do
      let view = UI.element (root decoded.inputs) decoded.props
      map (map (\html -> { html, props: raw })) (SSR.renderToStringAsync view)

hydrate :: forall name version flags props. Application name version flags (Record props) -> Json -> Element -> Effect (Either Error (Effect Unit))
hydrate app@(Application _ _ _ (Component root)) raw node = case inspect app raw of
  Left err -> pure (Left (error err))
  Right payload -> Web.hydrate (UI.element (root payload.inputs) payload.props) node

-- | Text for a script element with type application/json.
foreign import scriptData :: Json -> String
