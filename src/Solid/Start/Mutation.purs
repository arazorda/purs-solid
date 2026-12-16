-- | One in-flight submission per hook. Retries reuse the original input and key.
module Solid.Start.Mutation (class Mutation, useMutation, idempotent, module Edits, Conflict, versioned, module Exports, Controls) where

import Prelude

import Control.Promise (Promise, fromAff)
import Data.Argonaut.Core (Json)
import Data.Either (Either(..))
import Data.Maybe (Maybe(..))
import Data.Tuple.Nested ((/\))
import Effect (Effect)
import Effect.Aff (Aff)
import Effect.Exception (Error)
import Effect.Ref as Ref
import Solid.Event as Event
import Solid.Internal.Id (Id)
import Solid.Internal.Revision (Change(..), Revision)
import Solid.Internal.Revision (Change, edit) as Edits
import Solid.Internal.Scope (Event, EventFor(..), Load(..))
import Solid.Internal.Serializable (class Serializable, decodeAff, wire)
import Solid.Internal.ServerFunction (Attempt(..), Endpoint, Retryable, RetryMode, WriteMode)
import Solid.Internal.ServerFunction (Retryable) as Exports
import Solid.Internal.Setup (Setup, SetupFor(..))
import Solid.Setup (shared)
import Solid.Signal (Accessor, createSignal, set)
import Solid.Start.ServerFunction (ServerMutation, call, serverMutation)

type Conflict entity = { currentRevision :: Revision entity }

-- | The adapter must compare and write atomically in the same transaction.
-- | A stale revision is a domain outcome, separate from a transport failure.
versioned
  :: forall entity a b
   . Serializable a
  => Serializable b
  => (Id entity -> Revision entity -> a -> Aff (Either (Conflict entity) b))
  -> ServerMutation (Change entity a) (Either (Conflict entity) b)
versioned commit = serverMutation \(Change { id, expectedRevision, change }) -> commit id expectedRevision change

-- | Authenticate every attempt, including cache hits. Persist the key with
-- | the write to cover restarts, other workers and ambiguous failures.
idempotent :: forall a b. Serializable a => Serializable b => Aff String -> (String -> a -> Aff b) -> Retryable a b
idempotent principal write = deduplicate \raw -> fromAff do
  Attempt { key, input } <- (decodeAff raw :: Aff (Attempt a))
  scope <- principal
  pure { scope, key, input: wire.encode input, execute: fromAff (wire.encode <$> write key input) }

foreign import deduplicate
  :: forall a b
   . (Json -> Effect (Promise { scope :: String, key :: String, input :: Json, execute :: Effect (Promise Json) }))
  -> Retryable a b

type Controls a b e more =
  { pending :: Accessor Boolean
  , result :: Accessor (Maybe (Either Error b))
  , run :: a -> e -> Event Unit
  , submit :: a -> Event Unit
  | more
  }

class Mutation mode input a (more :: Row Type) | mode input -> a more where
  useMutation :: forall e b env. Serializable a => Serializable b => Endpoint mode input b -> SetupFor env (Controls a b e more)

instance Mutation WriteMode a a () where
  useMutation endpoint = shared do
    { pending, result, submit } <- install pure (call endpoint)
    pure { pending, result, submit, run: \input _ -> submit input }

instance Mutation RetryMode (Attempt a) a (retry :: Event Unit) where
  useMutation endpoint = shared do
    { pending, result, submit, retry } <- install prepare (call endpoint)
    pure { pending, result, submit, retry, run: \input _ -> submit input }
    where
    prepare input = freshKey <#> \key -> Attempt { key, input }

foreign import freshKey :: Effect String

install
  :: forall a b request
   . (a -> Effect request)
  -> (request -> Aff b)
  -> Setup
       { pending :: Accessor Boolean, result :: Accessor (Maybe (Either Error b)), submit :: a -> Event Unit, retry :: Event Unit }
install prepare execute = do
  task <- Event.createTask Event.Latest
  pending /\ setPending <- createSignal false
  result /\ setResult <- createSignal Nothing
  busy <- Setup (Ref.new false)
  failed <- Setup (Ref.new Nothing)
  let
    start request = do
      Event (Ref.write true busy)
      Event (Ref.write Nothing failed)
      set setPending true
      set setResult Nothing
      Event.send task (Load (execute request)) \outcome -> do
        case outcome of
          Left _ -> Event (Ref.write (Just request) failed)
          Right _ -> pure unit
        Event (Ref.write false busy)
        set setResult (Just outcome)
        set setPending false
    submit input = do
      active <- Event (Ref.read busy)
      unless active (Event (prepare input) >>= start)
    retry = Event (Ref.read failed) >>= case _ of
      Nothing -> pure unit
      Just request -> start request
  pure { pending, result, submit, retry }
