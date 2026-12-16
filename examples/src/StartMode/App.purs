module Examples.StartMode.App
  ( app
  ) where

import Prelude

import DOM.HTML.Indexed.ButtonType (ButtonType(..))
import Data.Tuple.Nested ((/\))
import Effect.Aff (Aff, launchAff_)
import Effect.Class (liftEffect)
import Examples.StartMode.Api as Api
import Examples.StartMode.Footer as Footer
import Solid.Async (createAsyncWith, serialized)
import Solid.Component as Component
import Solid.Control as Control
import Solid.DOM.HTML as H
import Solid.JSX (JSX, empty)
import Solid.Signal (createSignal, set)
import Solid.Start.ServerFunction (call, load)

greet :: String -> Aff String
greet = call Api.greet

app :: Component.Component {}
app = Component.component \_ -> do
  greeting /\ _ <- createAsyncWith { ssr: serialized } (pure (load Api.greet "page"))
  reply /\ setReply <- createSignal "not asked"
  pure $ H.main {}
    [ H.h1 {} "start mode"
    , Control.await (H.p {} "loading") greeting (H.p { id: "greeting" })
    , H.button
        { id: "ask"
        , type: ButtonButton
        , onClick: \_ -> launchAff_ (greet "button" >>= liftEffect <<< set setReply)
        }
        "ask the server"
    , H.p { id: "reply" } reply
    , Component.element footer { fallback: empty }
    ]

footer :: Component.Component { fallback :: JSX }
footer = Component.lazy Footer.footer
