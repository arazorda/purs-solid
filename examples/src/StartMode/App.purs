module Examples.StartMode.App
  ( app
  ) where

import Prelude

import DOM.HTML.Indexed.ButtonType (ButtonType(..))
import Data.Either (either)
import Data.Maybe (maybe)
import Data.Tuple.Nested ((/\))
import Effect.Exception (message)
import Examples.StartMode.Api as Api
import Examples.StartMode.Footer as Footer
import Solid.Router as Router
import Solid.Setup (Setup)
import Solid.Router.Query (useQuery)
import Solid.Start.Mutation (useMutation)
import Solid.Component as Component
import Solid.Control as Control
import Solid.DOM.HTML as H
import Solid.Event as Event
import Solid.JSX (JSX, empty)
import Solid.Signal (createSignal, set)
import Solid.Start.ServerFunction (load)

app :: Component.Component {}
app = Component.component \_ -> do
  router <- Router.createRouter { routes: [ Router.route @"/" \_ -> home ] }
  pure $ Router.routerView router pure

home :: Setup JSX
home = do
  greeting <- useQuery Api.greet (pure "page")
  ticket <- useMutation Api.issueTicket
  ask <- Event.latest
  reply /\ setReply <- createSignal "not asked"
  pure $ H.main {}
    [ H.h1 {} "start mode"
    , Control.await (H.p {} "loading") greeting.data (H.p { id: "greeting" })
    , H.button
        { id: "ask"
        , type: ButtonButton
        , onClick: Event.handler \_ -> ask (load Api.greet "button") (set setReply <<< either message identity)
        }
        "ask the server"
    , H.p { id: "reply" } reply
    , H.button { id: "ticket", disabled: ticket.pending, onClick: Event.handle (pure "Ada") ticket.run } "Issue ticket"
    , H.button { id: "retry", disabled: ticket.pending, onClick: Event.handler \_ -> ticket.retry } "Try again"
    , H.p { id: "status" } (maybe "" (either (const "failed") identity) <$> ticket.result)
    , Component.element footer { fallback: empty }
    ]

footer :: Component.Component { fallback :: JSX }
footer = Component.lazy Footer.footer
