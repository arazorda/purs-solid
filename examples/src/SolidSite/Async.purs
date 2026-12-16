-- | Solid 2.0 homepage Async example: cascading async memos and derived
-- | writable signals with pending state and no sync effects.
module Examples.SolidSite.Async
  ( app
  , main
  ) where

import Prelude

import Data.Array as Array
import Data.Maybe (fromMaybe, maybe)
import Data.Tuple.Nested ((/\))
import Effect (Effect)
import Effect.Aff (Milliseconds(..))
import Solid.Async as Async
import Solid.Component as Component
import Solid.Control as Control
import Solid.DOM (targetValue)
import Solid.DOM.HTML as H
import Solid.Event as Event
import Solid.JSX (text)
import Solid.JSX as JSX
import Solid.Owned as Owned
import Solid.Reactivity (deriveWritableMemo, setMemo)
import Solid.Web (mountAt)

getStates :: Async.Load (Array String)
getStates = Async.delay (Milliseconds 500.0) $>
  [ "California"
  , "Florida"
  , "New York"
  , "Texas"
  ]

getCities :: String -> Async.Load (Array String)
getCities state = Async.delay (Milliseconds 500.0) $> case state of
  "California" -> [ "Los Angeles", "San Francisco", "San Diego" ]
  "Florida" -> [ "Miami", "Orlando", "Tampa" ]
  "New York" -> [ "New York City", "Buffalo", "Rochester" ]
  "Texas" -> [ "Houston", "Dallas", "Austin" ]
  _ -> []

-- region ex-async
app :: Component.Component {}
app = Component.scoped \_ -> do
  states <- Owned.async (pure getStates)
  state /\ setState <- deriveWritableMemo (fromMaybe "" <<< Array.head <$> states.data)
  cities <- Owned.asyncFrom (getCities <$> state)
  city /\ setCity <- deriveWritableMemo (fromMaybe "" <<< Array.head <$> cities.data)

  let
    ready =
      { states: _, cities: _, state: _, city: _ }
        <$> states.data
        <*> cities.data
        <*> state
        <*> city

  pure $ Control.awaitMemo (H.p {} "Loading…") ready \view ->
    JSX.fragment
      [ H.select { onChange: Event.handler \ev -> targetValue ev >>= maybe (pure unit) (setMemo setState) }
          [ Control.forEachMemo (_.states <$> view) \name -> pure (H.option {} name) ]
      , text " "
      , H.select
          { disabled: Owned.isPending cities.data
          , onChange: Event.handler \ev -> targetValue ev >>= maybe (pure unit) (setMemo setCity)
          }
          [ Control.forEachMemo (_.cities <$> view) \name -> pure (H.option {} name) ]
      , H.p {} ((\v -> "Selection: " <> v.city <> ", " <> v.state) <$> view)
      ]

-- endregion

main :: Effect Unit
main = mountAt "app" (Component.element app {})
