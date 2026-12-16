module Examples.Hydration.App
  ( app
  ) where

import Prelude

import DOM.HTML.Indexed.ButtonType (ButtonType(..))
import Data.Maybe (Maybe(..))
import Data.Tuple.Nested ((/\))
import Effect.Aff (Milliseconds(..))
import Solid.Application as Application
import Solid.Render as Render
import Solid.Async (Load, createAsyncWith, delay, onLoad, withCodec)
import Solid.Codec as Codec
import Solid.Control as Control
import Solid.DOM.HTML as H
import Solid.DOM.SVG as S
import Solid.Event as Event
import Solid.JSX (text)
import Solid.Lifecycle (onSettled)
import Solid.Scope (Sink)
import Solid.Signal (createSignal, modify_, set)

fetchGreeting :: Load String
fetchGreeting = do
  delay (Milliseconds 5.0)
  pure "greeting from the server"

-- | `onFetch` runs whenever the async greeting is fetched.
type Flags = (premium :: Boolean, "</script>" :: Boolean)

app :: { onFetch :: Sink Unit } -> Application.Application "hydration" "v2" Flags {}
app hooks = Application.application @"hydration" @"v2" "fixture-build" { premium: false, "</script>": false } Codec.derived
  (Application.component \_ -> Application.element root hooks)

root :: Application.Component Flags { onFetch :: Sink Unit }
root = Application.component \{ onFetch } -> do
  inputs <- Render.inputs
  premium <- Render.flag @"premium"
  settled /\ setSettled <- createSignal false
  Application.setup $ onSettled (set setSettled true)
  count /\ setCount <- createSignal 0
  items /\ setItems <- createSignal [ "alpha", "beta" ]
  detail /\ setDetail <- createSignal (Nothing :: Maybe String)
  greeting /\ _ <- Application.setup $ createAsyncWith { ssr: withCodec Codec.string } (pure (onLoad onFetch fetchGreeting))

  pure $ H.main { id: "hydration-app" }
    [ H.h1 {} (if premium then "Premium hydration" else "Hydration")
    , H.p { id: "render-inputs" } (inputs.now <> "|" <> inputs.locale <> "|" <> inputs.timeZone <> "|" <> show inputs.seed)
    , H.p { id: "checked-inputs" } (count <#> \n -> inputs.locale <> "|" <> inputs.timeZone <> "|" <> show inputs.seed <> "|" <> show n)
    , H.p { id: "settled" } ((if _ then "settled" else "rendering") <$> settled)
    , H.button
        { id: "increment"
        , type: ButtonButton
        , title: ("count " <> _) <<< show <$> count
        , class: { odd: (_ == 1) <<< (_ `mod` 2) <$> count }
        , onClick: Event.handler \_ -> modify_ setCount (_ + 1)
        }
        [ text "clicked ", text (show <$> count), text " times" ]
    , H.ul { id: "items" }
        (Control.forEach items \item -> pure (H.li {} item))
    , H.button { id: "add", type: ButtonButton, onClick: Event.handler \_ -> modify_ setItems (_ <> [ "gamma" ]) } "add"
    , H.button { id: "toggle", type: ButtonButton, onClick: Event.handler \_ -> modify_ setDetail (maybe' (Just "shown")) } "toggle"
    , Control.showMaybeElse detail (\value -> pure (H.p { id: "detail" } value)) (H.p { id: "no-detail" } "hidden")
    , Control.await (H.p {} "loading") greeting (H.p { id: "greeting" })
    , S.svg { viewBox: "0 0 10 10", width: "10" } [ S.circle { cx: "5", cy: "5", r: "4" } [] ]
    ]
  where
  maybe' next = case _ of
    Nothing -> next
    Just _ -> Nothing
