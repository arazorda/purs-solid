-- | Solid 2.0 homepage Projections example: 1,000-row selection updating only
-- | the two rows whose selection changed.
module Examples.SolidSite.Projections
  ( app
  , main
  ) where

import Prelude

import Data.Either (either)
import Data.Tuple.Nested ((/\))
import Effect (Effect)
import Effect.Aff (Milliseconds(..))
import Solid.Async as Async
import Solid.Component as Component
import Solid.Control as Control
import Solid.DOM.HTML as H
import Solid.Event as Event
import Solid.JSX as JSX
import Solid.Reactivity (createEffectWith)
import Solid.Scope as Scope
import Solid.Setup (newRef)
import Solid.Signal (createSignal, set)
import Solid.Store as Store
import Solid.Web (mountAt)

rowCount :: Int
rowCount = 1000

-- region ex-projections
app :: Component.Component {}
app = Component.scoped \_ -> do
  selected /\ setSelected <- createSignal 0
  checked /\ setChecked <- createSignal rowCount
  isSelected <- Component.setup (Store.createSelector identity selected)
  checks <- Component.setup (newRef 0)
  report <- Event.latest

  let
    select id = do
      Event.perform (Scope.writeRef 0 checks)
      set setSelected id
      report (Async.delay (Milliseconds 0.0) *> Async.perform (Scope.readRef checks))
        (either (const (pure unit)) (set setChecked))

    renderRow id = do
      let active = isSelected id
      createEffectWith { defer: true } active \_ -> Scope.perform (Scope.modifyRef (_ + 1) checks)
      pure $ H.li
        { style:
            { "list-style": "none"
            , cursor: "pointer"
            , "font-weight": active <#> \on -> if on then "bold" else "normal"
            }
        , onClick: Event.handler \_ -> select id
        }
        ("Row " <> show id)

  pure $ JSX.fragment
    [ H.p {} ((\n -> "Rows that re-ran on the last click: " <> show n) <$> checked)
    , H.ul { style: { height: "240px", overflow: "auto", padding: "0" } }
        [ Control.repeat (pure rowCount) renderRow ]
    ]

-- endregion

main :: Effect Unit
main = mountAt "app" (Component.element app {})
