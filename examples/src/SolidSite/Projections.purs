-- | Projections, from the Solid 2.0 homepage: of 1,000 rows, a click updates
-- | only the two whose selection changed.
module Examples.SolidSite.Projections
  ( app
  , main
  ) where

import Prelude

import Data.Tuple.Nested ((/\))
import Effect (Effect)
import Effect.Ref as Ref
import Solid.Component (setup)
import Solid.Control as C
import Solid.DOM.HTML as H
import Solid.JSX (JSX, fragment)
import Solid.Reactivity (createEffectWith, flush)
import Solid.Setup (liftSetup)
import Solid.Signal (createSignal, set)
import Solid.Store (createSelector)
import Solid.Web (mountAt)

-- region ex-projections
app :: JSX
app = setup do
  selected /\ setSelected <- createSignal 0
  updates /\ setUpdates <- createSignal 1000
  isSelected <- createSelector selected
  counter <- liftSetup $ Ref.new 0

  let
    select id = do
      Ref.write 0 counter
      set setSelected id
      flush
      Ref.read counter >>= set setUpdates

    row id = setup do
      let active = isSelected id
      createEffectWith { defer: true } active \_ -> pure unit <$ Ref.modify_ (_ + 1) counter
      pure $ H.li
        { style: { "list-style": "none", cursor: "pointer", "font-weight": active <#> if _ then "bold" else "normal" }
        , onClick: \_ -> select id
        }
        ("Row " <> show id)

  pure $ fragment
    [ H.p {} (updates <#> \n -> "Rows that re-ran on the last click: " <> show n)
    , H.ul { style: { height: "240px", overflow: "auto", padding: "0" } } [ C.repeat (pure 1000) row ]
    ]

-- endregion

main :: Effect Unit
main = mountAt "app" app
