-- | Router actions: mutations the router tracks. When one finishes the router
-- | applies its `Reply` (redirect, revalidation) and, unless the reply says
-- | otherwise, revalidates every query on screen. Bind a `RouterAction FormData b`
-- | to a POST form with `formAction`. For transactional steps and optimistic
-- | values, see `Solid.Action`.
module Solid.Router.Action
  ( RouterAction
  , routerAction
  , serverAction
  , formAction
  , useAction
  , useSubmit
  , Submission
  , useSubmissions
  , Submitting
  , onSubmit
  , onSettled
  ) where

import Prelude

import Control.Promise (Promise, fromAff, toAffE)
import Data.Argonaut.Core (Json)
import Data.Either (Either, either)
import Data.Function.Uncurried (Fn2, Fn3, runFn2, runFn3)
import Data.Maybe (Maybe(..))
import Data.Nullable (Nullable, toMaybe)
import Effect (Effect)
import Effect.Aff (Aff)
import Effect.Exception (Error)
import Effect.Exception as Exception
import Effect.Uncurried (EffectFn2, EffectFn4, runEffectFn2, runEffectFn4)
import Solid.Event as Event
import Solid.Internal.Codec (describe)
import Solid.Internal.Optimistic (class MonadOptimistic)
import Solid.Internal.Scope (Event, EventFor(..), Load(..))
import Solid.Internal.Serializable (class Serializable, wire)
import Solid.Internal.ServerFunction (ServerReply, checked)
import Solid.Internal.Setup (RouteSetup, SetupFor(..))
import Solid.Refined (SafeUrl, safeUrl)
import Solid.Signal (Accessor)
import Solid.Start.Response (Reply)
import Web.XHR.FormData (FormData)

foreign import data RouterAction :: Type -> Type -> Type

-- | `name` identifies the action (and its form URL); make it unique.
routerAction :: forall a b. String -> (a -> Aff (Reply b)) -> RouterAction a b
routerAction name run = runFn2 routerActionImpl name (fromAff <<< run)

-- | A server function as a router action, identified by the server function;
-- | its `Reply` travels in the response.
serverAction :: forall a b. Serializable a => Serializable b => ServerReply a b -> RouterAction a b
serverAction fn = serverActionImpl (checked fn) wire.encode
  (either (Exception.throw <<< ("Invalid action result: " <> _) <<< describe) pure <<< wire.decode)

-- | The URL a `<form method="post">` posts to. The router always delivers
-- | `FormData` to the action, normalizing URL-encoded form submissions too.
formAction :: forall b. RouterAction FormData b -> Either String SafeUrl
formAction = safeUrl <<< formActionImpl

foreign import formActionImpl :: forall b. RouterAction FormData b -> String

-- | Runs the action. `Nothing` when it replied with a redirect or a reload.
-- | Router 2 deprecates programmatic form action calls. Use a form for
-- | tracked submissions or call a server function or `Solid.Action` directly.
useAction :: forall a b. RouterAction a b -> RouteSetup (a -> Aff (Maybe b))
useAction act = Setup do
  run <- runFn3 useActionImpl Just Nothing act
  pure \input -> toAffE (run input)

-- | Submit from a DOM handler and dispatch the result in a fresh event.
useSubmit :: forall a b. Event.Policy -> RouterAction a b -> RouteSetup (a -> (Either Error (Maybe b) -> Event Unit) -> Event Unit)
useSubmit policy act = do
  task <- Event.createTask policy
  run <- useAction act
  pure (Event.send task <<< Load <<< run)

-- | A finished run worth showing: one with a result or an error.
type Submission a b =
  { input :: a
  , result :: Maybe b
  , error :: Maybe Error
  -- | Removes it from the list (callable in Event handlers).
  , clear :: Event Unit
  -- | Clears it and runs the action again with the same input (callable with Event.send).
  , retry :: Load (Maybe b)
  }

useSubmissions :: forall a b. RouterAction a b -> RouteSetup (Accessor (Array (Submission a b)))
useSubmissions act = Setup (map (map toSubmission) <$> runFn3 useSubmissionsImpl Just Nothing act)

toSubmission :: forall a b. SubmissionRep a b -> Submission a b
toSubmission rep =
  { input: rep.input
  , result: rep.result
  , error: toMaybe rep.error
  , clear: Event rep.clear
  , retry: Load (toAffE rep.retry)
  }

-- | Runs as a submission starts, inside its transaction: make optimistic writes
-- | here (`Solid.Action.setOptimistic`, `Solid.Store.updateOptimistic`).
newtype Submitting a = Submitting (Effect a)

derive newtype instance Functor Submitting
derive newtype instance Apply Submitting
derive newtype instance Applicative Submitting
derive newtype instance Bind Submitting
derive newtype instance Monad Submitting

instance MonadOptimistic Submitting where
  liftOptimistic = Submitting

-- | Register an optimistic submit hook owned by the current route scope.
-- | Cleaned up automatically when the route disposes.
onSubmit :: forall a b. RouterAction a b -> (a -> Submitting Unit) -> RouteSetup Unit
onSubmit act hook = Setup (runEffectFn2 onSubmitImpl act \input -> case hook input of Submitting effect -> effect)

-- | Register a post-settlement hook owned by the current route scope.
-- | Runs after every submission, including redirects and ones with no result.
onSettled :: forall a b. RouterAction a b -> (Submission a b -> Event Unit) -> RouteSetup Unit
onSettled act hook = Setup (runEffectFn4 onSettledImpl Just Nothing act \rep -> case hook (toSubmission rep) of Event effect -> effect)

type SubmissionRep a b =
  { input :: a
  , result :: Maybe b
  , error :: Nullable Error
  , clear :: Effect Unit
  , retry :: Effect (Promise (Maybe b))
  }

foreign import routerActionImpl :: forall a b. Fn2 String (a -> Effect (Promise (Reply b))) (RouterAction a b)

foreign import serverActionImpl :: forall a b. ServerReply a b -> (a -> Json) -> (Json -> Effect b) -> RouterAction a b

foreign import useActionImpl
  :: forall a b
   . Fn3 (forall x. x -> Maybe x) (forall x. Maybe x) (RouterAction a b) (Effect (a -> Effect (Promise (Maybe b))))

foreign import onSubmitImpl :: forall a b. EffectFn2 (RouterAction a b) (a -> Effect Unit) Unit

foreign import onSettledImpl
  :: forall a b
   . EffectFn4 (forall x. x -> Maybe x) (forall x. Maybe x) (RouterAction a b) (SubmissionRep a b -> Effect Unit) Unit

foreign import useSubmissionsImpl
  :: forall a b
   . Fn3 (forall x. x -> Maybe x) (forall x. Maybe x) (RouterAction a b) (Effect (Accessor (Array (SubmissionRep a b))))
