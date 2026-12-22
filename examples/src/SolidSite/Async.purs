-- | Async, from the Solid 2.0 homepage: a request that depends on another one,
-- | and selections that follow the loaded lists.
module Examples.SolidSite.Async
  ( app
  , main
  ) where

import Prelude

import Data.Array as Array
import Data.Maybe (fromMaybe)
import Data.Tuple.Nested ((/\))
import Effect (Effect)
import Effect.Aff (Aff, Milliseconds(..), delay)
import Solid.Async (awaited, createAsync, isPending)
import Solid.Component (setup)
import Solid.Control as C
import Solid.DOM (targetValue)
import Solid.DOM.HTML as H
import Solid.JSX (JSX, fragment, text)
import Solid.Reactivity (createWritableMemo)
import Solid.Signal (set)
import Solid.Web (mountAt)

getStates :: Aff (Array String)
getStates = delay (Milliseconds 500.0) $> [ "California", "Florida", "New York", "Texas" ]

getCities :: String -> Aff (Array String)
getCities state = delay (Milliseconds 500.0) $> case state of
  "California" -> [ "Los Angeles", "San Francisco", "San Diego" ]
  "Florida" -> [ "Miami", "Orlando", "Tampa" ]
  "New York" -> [ "New York City", "Buffalo", "Rochester" ]
  "Texas" -> [ "Houston", "Dallas", "Austin" ]
  _ -> []

-- region ex-async
app :: JSX
app = setup do
  states /\ _ <- createAsync (pure getStates)
  state /\ setState <- createWritableMemo (first <$> states)
  cities /\ _ <- createAsync (getCities <$> awaited state)
  city /\ setCity <- createWritableMemo (first <$> cities)

  pure $ C.await (H.p {} "Loading…") ({ states: _, state: _, cities: _, city: _ } <$> states <*> state <*> cities <*> city) \view ->
    fragment
      [ H.select { onChange: targetValue >=> set setState } [ C.forEach (_.states <$> view) (H.option {}) ]
      , text " "
      , H.select { disabled: isPending (_.cities <$> view), onChange: targetValue >=> set setCity }
          [ C.forEach (_.cities <$> view) (H.option {}) ]
      , H.p {} (view <#> \{ city: name, state: of' } -> "Selection: " <> name <> ", " <> of')
      ]
  where
  first = fromMaybe "" <<< Array.head

-- endregion

main :: Effect Unit
main = mountAt "app" app
