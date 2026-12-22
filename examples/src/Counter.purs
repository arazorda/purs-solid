module Examples.Counter where

import Prelude

import DOM.HTML.Indexed.ButtonType (ButtonType(..))
import Data.Array as Array
import Data.Tuple.Nested ((/\))
import Effect (Effect)
import Solid.Component (setup)
import Solid.Control as C
import Solid.DOM.HTML as H
import Solid.JSX (JSX, text)
import Solid.Reactivity (createMemo)
import Solid.Signal (createSignal, get, modify, set)
import Solid.Web (mount)

counterApp :: JSX
counterApp = setup do
  count /\ setCount <- createSignal 0
  step /\ setStep <- createSignal 1
  events /\ setEvents <- createSignal [ "Ready" ]
  trend <- createMemo $ count <#> \n ->
    if n == 0 then "balanced" else if n > 0 then "positive" else "negative"

  let
    log message = modify setEvents (_ <> [ message ])
    button label action = H.button { type: ButtonButton, onClick: \_ -> action } label
    preset n = button (show n) $ set setStep n *> log ("Step set to " <> show n)
    subtract = do
      by <- get step
      modify setCount (_ - by)
      log $ "Decremented by " <> show by
    add = do
      by <- get step
      modify setCount (_ + by)
      log $ "Incremented by " <> show by

  pure $ H.main { class: "counter-shell" }
    [ H.section { class: "counter-card" }
        [ H.h1 {} "Signal Counter"
        , H.p { class: "counter-subtitle" } "A small example focused on signals, memos, and list rendering."
        , H.div { class: "counter-readout" }
            [ H.span { class: "counter-value" } [ H.strong {} (show <$> count) ]
            , H.span { class: "counter-meta" }
                [ text "Doubled: "
                , H.span {} (show <<< (_ * 2) <$> count)
                , text " | Trend: "
                , H.span { class: trend } trend
                ]
            ]
        , H.div { class: "counter-actions" }
            [ button "- step" subtract
            , button "+ step" add
            , button "Reset" $ set setCount 0 *> log "Reset to zero"
            ]
        , H.div { class: "counter-presets" } $ [ text "Step presets:" ] <> map preset [ 1, 2, 5 ]
        , H.section { class: "counter-log" }
            [ H.div { class: "counter-log-head" }
                [ H.h2 {} "Event log", button "Clear" $ set setEvents [] ]
            , C.whenElse (Array.null <$> events)
                (H.p { class: "counter-empty" } "No events yet.")
                (H.ol {} [ C.forEachUnkeyed events (H.li {}) ])
            ]
        ]
    ]

main :: Effect Unit
main = mount counterApp
