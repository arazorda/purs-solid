module Examples.Hydration.App
  ( app
  ) where

import Prelude

import DOM.HTML.Indexed.ButtonType (ButtonType(..))
import Data.Maybe (Maybe(..), maybe)
import Data.Tuple.Nested ((/\))
import Effect (Effect)
import Effect.Aff (Milliseconds(..), delay)
import Effect.Class (liftEffect)
import Solid.Async (createAsyncWith, createAsyncWithInitial, serialized)
import Solid.Component (component)
import Solid.Control as C
import Solid.DOM.HTML as H
import Solid.DOM.SVG as S
import Solid.JSX (JSX, text)
import Solid.Setup (onSettled)
import Solid.Signal (createSignal, modify, set)
import Solid.Store (createAsyncStoreWith, focus, value)

-- | `onFetch` runs whenever an async server source is loaded.
app :: { onFetch :: Effect Unit } -> JSX
app = component \{ onFetch } -> do
  settled /\ setSettled <- createSignal false
  onSettled $ set setSettled true $> pure unit
  count /\ setCount <- createSignal 0
  items /\ setItems <- createSignal [ "alpha", "beta" ]
  detail /\ setDetail <- createSignal Nothing
  greeting /\ _ <- createAsyncWith { ssr: serialized } $ pure do
    liftEffect onFetch
    delay (Milliseconds 5.0)
    pure (Just "greeting from the server")
  loadedStore <- createAsyncStoreWith { ssr: serialized } $ pure do
    liftEffect onFetch
    delay (Milliseconds 5.0)
    pure { title: "store from the server" }
  initialGreeting /\ _ <- createAsyncWithInitial { ssr: serialized } "provisional" $ pure do
    liftEffect onFetch
    delay (Milliseconds 5.0)
    pure "settled from the server"

  pure $ H.main {}
    [ H.p { id: "settled" } (settled <#> if _ then "settled" else "rendering")
    , H.button
        { id: "increment"
        , type: ButtonButton
        , title: append "count " <<< show <$> count
        , class: { odd: (_ == 1) <<< (_ `mod` 2) <$> count }
        , onClick: \_ -> modify setCount (_ + 1)
        }
        [ text "clicked ", text (show <$> count), text " times" ]
    , H.ul { id: "items" } (C.forEach items (H.li {}))
    , H.button { id: "add", type: ButtonButton, onClick: \_ -> modify setItems (_ <> [ "gamma" ]) } "add"
    , H.button { id: "toggle", type: ButtonButton, onClick: \_ -> modify setDetail (maybe (Just "shown") (const Nothing)) } "toggle"
    , H.p { id: "opt-attr", title: detail } "opt"
    , C.showMaybeElse detail (H.p { id: "detail" }) (H.p { id: "no-detail" } "hidden")
    , C.await (H.p {} "loading") greeting \v -> H.p { id: "greeting" } (maybe "nothing" identity <$> v)
    , C.loading (H.p {} "loading store") $ C.suspendStore loadedStore.store \store ->
        H.p { id: "store-title" } (value (focus @"title" store))
    , H.p { id: "initial-async" } initialGreeting
    , S.svg { viewBox: "0 0 10 10", width: "10" } [ S.circle { cx: "5", cy: "5", r: "4" } [] ]
    ]
