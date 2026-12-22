module Examples.StartMode.App
  ( app
  ) where

import Prelude

import DOM.HTML.Indexed.ButtonType (ButtonType(..))
import DOM.HTML.Indexed.FormMethod (FormMethod(..))
import Data.Array as Array
import Data.Maybe (fromMaybe)
import Data.Tuple.Nested ((/\))
import Effect.Aff (launchAff_)
import Examples.StartMode.Api as Api
import Examples.StartMode.Footer as Footer
import Solid.Component (lazy, setup)
import Solid.Control as C
import Solid.DOM.HTML as H
import Solid.JSX (JSX)
import Solid.Router (createRouter, route, routerView)
import Solid.Router.Action (FormAction, actionUrl, serverFormAction, useSubmissions)
import Solid.Router.Query (Query, queryServer, useQuery)
import Solid.Signal (createSignal, set)
import Solid.Start.ServerFunction (call)

greeting :: Query String String
greeting = queryServer Api.greet

signUp :: FormAction String
signUp = serverFormAction Api.signUp

app :: JSX
app = setup do
  router <- createRouter
    { routes:
        [ route @"/" \_ -> home
        , route @"/welcome/:name" \params -> H.p { id: "welcome" } (append "welcome " <<< _.name <$> params)
        ]
    }
  pure $ routerView router identity

home :: JSX
home = setup do
  greeted /\ _ <- useQuery greeting (pure "page")
  answer /\ setAnswer <- createSignal "not asked"
  submissions <- useSubmissions signUp
  pure $ H.main {}
    [ C.await (H.p {} "loading") greeted (H.p { id: "greeting" })
    , H.button { id: "ask", type: ButtonButton, onClick: \_ -> launchAff_ $ call Api.greet "button" >>= set setAnswer } "ask"
    , H.p { id: "answer" } answer
    , H.form { action: actionUrl signUp, method: POST }
        [ H.input { name: "name" }
        , H.button { id: "sign-up" } "sign up"
        , H.p { id: "problem" } (submissions <#> fromMaybe "" <<< (_ >>= _.result) <<< Array.last)
        ]
    , C.loading (H.p {} "loading") $ lazy Footer.footer { label: "loaded lazily" }
    ]
