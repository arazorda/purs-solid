module Examples.StartMode.App
  ( app
  ) where

import Prelude

import DOM.HTML.Indexed.ButtonType (ButtonType(..))
import Data.Either (either)
import Data.Tuple.Nested ((/\))
import Effect.Exception (message)
import Examples.StartMode.Api as Api
import Examples.StartMode.Footer as Footer
import Solid.Async (createAsyncWith, serialized)
import Solid.Component as Component
import Solid.Control as Control
import Solid.DOM.HTML as H
import Solid.Event as Event
import Solid.JSX (JSX, empty)
import Solid.Signal (createSignal, set)
import Solid.Start.ServerFunction (load)

app :: Component.Component {}
app = Component.component \_ -> do
  greeting /\ _ <- createAsyncWith { ssr: serialized } (pure (load Api.greet "page"))
  task <- Event.createTask Event.Latest
  reply /\ setReply <- createSignal "not asked"
  pure $ H.main {}
    [ H.h1 {} "start mode"
    , Control.await (H.p {} "loading") greeting (H.p { id: "greeting" })
    , H.button
        { id: "ask"
        , type: ButtonButton
        , onClick: Event.handler \_ -> Event.send task (load Api.greet "button") (set setReply <<< either message identity)
        }
        "ask the server"
    , H.p { id: "reply" } reply
    , Component.element footer { fallback: empty }
    ]

footer :: Component.Component { fallback :: JSX }
footer = Component.lazy Footer.footer
