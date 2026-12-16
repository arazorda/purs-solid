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
import Solid.Router as Router
import Solid.Router.Query (useQuery)
import Solid.Start.Mutation as Mutation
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

home :: Router.RouteSetup JSX
home = do
  greeting <- useQuery Api.greet (pure "page")
  ticket <- Mutation.useMutation Api.issueTicket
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
    , Mutation.view ticket
        { idle: empty
        , pending: H.p { id: "status" } "Issuing…"
        , succeeded: H.p { id: "status" }
        , failed: \_ retry -> H.div {}
            [ H.p { id: "status" } "failed"
            , H.button { id: "retry", onClick: retry } "Try again"
            ]
        }
    , Component.element footer { fallback: empty }
    ]

footer :: Component.Component { fallback :: JSX }
footer = Component.lazy Footer.footer
