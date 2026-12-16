module Site.Samples.Boundaries where

import Prelude

import App.Api as Api
import Data.Either (Either(..))
import Solid.Application as Application
import Solid.Codec as Codec
import Solid.Control as Control
import Solid.DOM.HTML as H
import Solid.Event as Event
import Solid.JSX (JSX, empty)
import Solid.Refined (UserEntity)
import Solid.Render as Render
import Solid.Revision (Snapshot)
import Solid.Router as Router
import Solid.Router.Query (useQuery)
import Solid.Setup (Setup)
import Solid.Signal (Accessor)
import Solid.Start.Mutation as Mutation
import Solid.Start.ServerFunction (ServerMutation)

-- region route-query
greeting :: Router.Page (name :: String)
greeting = Router.page \params -> do
  message <- useQuery Api.greet (_.name <$> params)
  pure $ Control.await (H.p {} "Loading…") message.data (H.h1 {})

hello :: Router.Route
hello = Router.route @"/hello/:name" greeting

-- endregion

-- region application-flags
type Flags = (premium :: Boolean)
type Profile = { name :: String }

profile :: Application.Component Flags Profile
profile = Application.component \props -> do
  locale <- Render.locale
  premium <- Render.flag @"premium"
  pure $ H.h1 { lang: locale }
    (if premium then props.name <> " ★" else props.name)

app :: Application.Application "profile" "v2" Flags Profile
app = Application.application @"profile" @"v2" "build-42"
  { premium: false }
  Codec.derived
  profile

-- endregion

-- region revision-edit
rename
  :: Snapshot UserEntity { name :: String, active :: Boolean }
  -> String
  -> Mutation.Change UserEntity { name :: String }
rename original name = Mutation.edit original { name }

-- endregion

-- region revision-save
saveButton
  :: ServerMutation (Mutation.Change UserEntity { name :: String })
       (Either (Mutation.Conflict UserEntity) String)
  -> Snapshot UserEntity { name :: String, active :: Boolean }
  -> Accessor String
  -> Setup JSX
saveButton saveName original draft = do
  save <- Mutation.useMutation saveName
  pure $ H.section {}
    [ H.button
        { disabled: save.pending
        , onClick: Event.handle (rename original <$> draft) save.run
        }
        "Save"
    , Mutation.view save
        { idle: empty
        , pending: H.p {} "Saving…"
        , succeeded: case _ of
            Left _ -> H.p {} "This profile changed. Reload before saving."
            Right _ -> H.p {} "Saved"
        , failed: \_ -> H.p {} "Could not save."
        }
    ]

-- endregion

-- region mutation-states
ticketButton :: Mutation.Retryable String String -> Accessor String -> Setup JSX
ticketButton issueTicket name = do
  ticket <- Mutation.useMutation issueTicket
  pure $ Mutation.view ticket
    { idle: H.button { onClick: Event.handle name ticket.run } "Issue ticket"
    , pending: H.button { disabled: true } "Issuing…"
    , succeeded: H.p {}
    , failed: \_ retry -> H.button { onClick: retry } "Try again"
    }
-- endregion
