module Site.Samples.Comparisons where

import Prelude

import Data.Either (Either(..), either)
import Data.Maybe (Maybe, fromMaybe)
import Data.Tuple.Nested ((/\))
import Effect (Effect)
import Effect.Aff (Aff)
import Solid.Application as Application
import Solid.Async (Load, createAsync)
import Solid.Boundary as Boundary
import Solid.Browser as Browser
import Solid.Codec as Codec
import Solid.Component as Component
import Solid.Control as Control
import Solid.DOM (html)
import Solid.DOM.Aria as Aria
import Solid.DOM.HTML as H
import Solid.Event as Event
import Solid.JSX (JSX)
import Solid.KeyedArray as Keyed
import Solid.Lifecycle (onSettled)
import Solid.Owned as Owned
import Solid.Reactivity (createMemo, observeMemo)
import Solid.Refined as Refined
import Solid.Render as Render
import Solid.Revision (Snapshot)
import Solid.Root as Root
import Solid.Router as Router
import Solid.Router.Path (href)
import Solid.Router.Search (searchParams, useSearch)
import Solid.Sanitize (sanitize)
import Solid.Scope as Scope
import Solid.Setup (Setup)
import Solid.Signal (Accessor, Binding, createSignal, modify_, set)
import Solid.Start.Mutation as Mutation
import Solid.Start.Read as Read
import Solid.Start.RequestEvent as Request
import Solid.Start.ServerFunction as Server
import Solid.Store as Store

-- region cmp-phases
counter :: Component.Component {}
counter = Component.scoped \_ -> do
  count /\ setCount <- createSignal 0
  doubled <- createMemo ((_ * 2) <$> count)
  -- Sink can update external state (like document.title), never signals
  observeMemo doubled (Scope.perform <<< Scope.setTitle <<< show)
  pure $ H.button
    { onClick: Event.handler \_ -> modify_ setCount (_ + 1) }
    (show <$> doubled)

-- endregion

-- region cmp-ownership
detached :: Aff Int
detached = Root.withRoot do
  input /\ writer <- Root.signal 1
  doubled <- Root.memo ((_ * 2) <$> input)
  Root.write writer 3
  Root.flush
  -- Only plain values can leave the region; handles are tied to `s`
  Root.read doubled

-- endregion

-- region cmp-tasks
profile :: (Int -> Load String) -> Component.Component { id :: Accessor Int }
profile fetchName = Component.scoped \props -> do
  name <- Owned.signal ""
  -- Latest cancels superseded work and drops completions after unmount
  run <- Event.latest
  pure $ H.button
    { onClick: Event.handle props.id \id _ ->
        run (fetchName id) (either (\_ -> name.set "Error") name.set)
    }
    name.value

-- endregion

-- region cmp-async
userCard
  :: (Int -> String -> Load { name :: String })
  -> Accessor Int
  -> Accessor String
  -> Setup JSX
userCard fetchUser id activeTab = do
  -- Every reactive dependency is captured before the Load begins
  user /\ _ <- createAsync (fetchUser <$> id <*> activeTab)
  pure $ Control.await (H.p {} "Loading…") user \ready ->
    H.h1 {} (_.name <$> ready)

-- endregion

-- region cmp-router
userPage :: Router.Page (id :: Int)
userPage = Router.page \params -> do
  nav <- Router.useNavigate
  search <- useSearch @(tab :: Maybe String)
  let
    label { id } { tab } =
      "User " <> show id <> " · " <> fromMaybe "profile" tab
  pure $ H.a
    { href: href @"/users/:id<int>" { id: 7 }
    , onClick: Event.handler \_ -> Router.navigateTo @"/" nav {}
    }
    (label <$> params <*> searchParams search)

-- endregion

-- region cmp-server-rw
-- ServerQuery runs in Read: no MonadEffect, cannot write to a DB
getUser :: Server.ServerQuery Int String
getUser = Server.serverQuery \id ->
  Read.getText ("https://api.example.com/users/" <> show id)

-- endregion

-- region cmp-revisions
renameProfile
  :: Snapshot Refined.UserEntity { name :: String, active :: Boolean }
  -> String
  -> Mutation.Change Refined.UserEntity { name :: String }
renameProfile original draftName =
  -- Keeps original ID + revision; rejects `id`, `revision` or unknown fields
  Mutation.edit original { name: draftName }

-- endregion

-- region cmp-mutations
issueButton :: Mutation.Retryable String String -> Accessor String -> Setup JSX
issueButton issueTicket name = do
  ticket <- Mutation.useMutation issueTicket
  pure $ Mutation.view ticket
    { idle: H.button { onClick: Event.handle name ticket.run } "Issue ticket"
    , pending: H.button { disabled: true } "Issuing…"
    , succeeded: H.p {}
    -- Retry handler is only available here and reuses the original input + key
    , failed: \_ retry -> H.button { onClick: retry } "Try again"
    }

-- endregion

-- region cmp-collections
type Todo = { id :: Refined.UserId, title :: String }

todoList :: Array Todo -> Setup JSX
todoList incoming = case Keyed.fromArray @"id" incoming of
  Left (Keyed.DuplicateKey _) -> pure (H.p {} "Duplicate row ID")
  Right valid -> do
    todos <- Store.collection @"id" valid
    pure $ H.ul {} $ Control.forEachRow todos \todo ->
      H.li
        { onClick: Event.handle (_.id <$> todo) \id _ ->
            Store.patch todos id { title: "Done" }
        }
        (_.title <$> todo)

-- endregion

-- region cmp-dom
profileBanner :: Refined.SafeUrl -> String -> Binding String -> Accessor Boolean -> JSX
profileBanner url bio input isOpen =
  H.div { "aria-live": Aria.Polite }
    [ H.a { href: url } "Website"
    , H.p {} (html (sanitize bio))
    , H.input { bindValue: input, "aria-expanded": isOpen }
    ]

-- endregion

-- region cmp-codecs
data Order

type OrderRow =
  { id :: Refined.Id Order
  , amount :: Refined.FiniteNumber
  , note :: Maybe (Maybe String)
  }

parseOrders :: String -> Either String (Array OrderRow)
parseOrders = Boundary.parse (Codec.derived :: Codec.Codec (Array OrderRow))

locals :: Request.Registry "docs-compare" (greeter :: Codec.Codec String)
locals = Request.registry @"docs-compare" { greeter: Codec.string }

readGreeter :: Request.RequestEvent -> Effect (Maybe String)
readGreeter = Request.readLocal @"greeter" locals

-- endregion

-- region cmp-hydration
type Flags = (premium :: Boolean)

banner :: Application.Component Flags {}
banner = Application.component \_ -> do
  now <- Render.now
  premium <- Render.flag @"premium"
  width /\ setWidth <- Application.setup (createSignal 0)
  Application.setup (onSettled (Browser.onResize (set setWidth <<< _.width)))
  pure $ H.h1 { "data-w": show <$> width }
    (if premium then "Pro (" <> show now <> ")" else "Free")
-- endregion
