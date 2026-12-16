-- | One in-flight submission per hook. Retries reuse the original input and key.
module Solid.Start.Mutation (class Mutation, useMutation, idempotent, idempotentVersioned, module Edits, Conflict, versioned, module Exports, Controls, Status, Retry, view) where

import Prelude

import Control.Promise (Promise, fromAff)
import Data.Argonaut.Core (Json)
import Data.Either (Either(..))
import Data.Tuple.Nested ((/\))
import Effect (Effect)
import Effect.Aff (Aff)
import Effect.Exception (Error)
import Effect.Ref as Ref
import Prim.Row as Row
import Solid.Event as Event
import Solid.Internal.Id (Id)
import Solid.Internal.Revision (Change(..), Revision)
import Solid.Internal.Revision (Change, edit) as Edits
import Solid.Internal.Scope (Cleanup(..), Event, EventFor(..), Load(..))
import Solid.Internal.Serializable (class Serializable, decodeAff, wire)
import Solid.Internal.ServerFunction (Attempt(..), Endpoint, Retryable, RetryMode, WriteMode)
import Solid.Internal.ServerFunction (Retryable) as Exports
import Solid.Internal.Setup (Setup, SetupFor(..))
import Solid.JSX (JSX, reactive)
import Solid.Lifecycle (onCleanup)
import Solid.Setup (shared)
import Web.UIEvent.MouseEvent (MouseEvent)
import Solid.Signal (Accessor, createSignal, set)
import Solid.Start.ServerFunction (ServerMutation, call, serverMutation)

type Conflict entity = { currentRevision :: Revision entity }

-- | The adapter must compare and write atomically in the same transaction.
-- | A stale revision is a domain outcome, separate from a transport failure.
versioned
  :: forall entity patch b
   . Row.Lacks "id" patch
  => Row.Lacks "revision" patch
  => Row.Lacks "expectedRevision" patch
  => Serializable (Record patch)
  => Serializable b
  => (Id entity -> Revision entity -> Record patch -> Aff (Either (Conflict entity) b))
  -> ServerMutation (Change entity (Record patch)) (Either (Conflict entity) b)
versioned commit = serverMutation \(Change { id, expectedRevision, change }) -> commit id expectedRevision change

-- | Authenticate every attempt before decoding, including cache hits. Persist
-- | the key with the write to cover restarts, other workers and ambiguous failures.
idempotent :: forall a b. Serializable a => Serializable b => Aff String -> (String -> a -> Aff b) -> Retryable a b
idempotent principal write = deduplicate \raw -> fromAff do
  scope <- principal
  Attempt { key, input } <- (decodeAff raw :: Aff (Attempt a))
  pure { scope, key, input: wire.encode input, execute: fromAff (wire.encode <$> write key input) }

-- | Combine optimistic concurrency checks with idempotent retry deduplication.
idempotentVersioned
  :: forall entity patch b
   . Row.Lacks "id" patch
  => Row.Lacks "revision" patch
  => Row.Lacks "expectedRevision" patch
  => Serializable (Record patch)
  => Serializable b
  => Aff String
  -> (String -> Id entity -> Revision entity -> Record patch -> Aff (Either (Conflict entity) b))
  -> Retryable (Change entity (Record patch)) (Either (Conflict entity) b)
idempotentVersioned principal commit =
  idempotent principal \key (Change { id, expectedRevision, change }) -> commit key id expectedRevision change

foreign import deduplicate
  :: forall a b
   . (Json -> Effect (Promise { scope :: String, key :: String, input :: Json, execute :: Effect (Promise Json) }))
  -> Retryable a b

-- | Bind directly to onClick. Only the current failed attempt can be retried.
type Retry = MouseEvent -> Event.Dispatch

data Status b failure
  = Idle
  | Pending
  | Succeeded b
  | Failed (failure -> JSX)

type Controls a b e failure =
  { pending :: Accessor Boolean
  , status :: Accessor (Status b failure)
  , run :: a -> e -> Event Unit
  , submit :: a -> Event Unit
  }

-- | A plain write supplies only an Error. A retryable write also supplies
-- | the handler for that exact request, including its original key and input.
view
  :: forall a b e failure
   . Controls a b e failure
  -> { idle :: JSX, pending :: JSX, succeeded :: b -> JSX, failed :: failure }
  -> JSX
view controls cases = reactive $ controls.status <#> case _ of
  Idle -> cases.idle
  Pending -> cases.pending
  Succeeded value -> cases.succeeded value
  Failed render -> render cases.failed

class Mutation mode input a failure | mode input -> a failure where
  useMutation :: forall e b env. Serializable a => Serializable b => Endpoint mode input b -> SetupFor env (Controls a b e failure)

instance Mutation WriteMode a a (Error -> JSX) where
  useMutation endpoint = shared $ install pure (call endpoint) \err _ render -> render err

instance Mutation RetryMode (Attempt a) a (Error -> Retry -> JSX) where
  useMutation endpoint = shared $ install prepare (call endpoint) \err retry render -> render err retry
    where
    prepare input = freshKey <#> \key -> Attempt { key, input }

foreign import freshKey :: Effect String

install
  :: forall a b e failure request
   . (a -> Effect request)
  -> (request -> Aff b)
  -> (Error -> Retry -> failure -> JSX)
  -> Setup (Controls a b e failure)
install prepare execute failure = do
  task <- Event.createTask Event.Latest
  status /\ publish <- createSignal Idle
  -- Solid batches signal updates. Invalidate a retained handler synchronously
  -- even when two clicks arrive before the next reactive flush.
  busy <- Setup (Ref.new false)
  revoke <- Setup (Ref.new (pure unit :: Effect Unit))
  let
    invalidate = do
      join (Ref.read revoke)
      Ref.write (pure unit) revoke
    start request = do
      Event invalidate
      Event (Ref.write true busy)
      set publish Pending
      Event.send task (Load (execute request)) \outcome -> do
        Event (Ref.write false busy)
        case outcome of
          Right value -> set publish (Succeeded value)
          Left err -> do
            live <- Event (Ref.new true)
            Event (Ref.write (Ref.write false live) revoke)
            let
              retry = Event.handler \_ -> do
                current <- Event (Ref.read live)
                when current (start request)
            set publish (Failed (failure err retry))
    submit input = do
      active <- Event (Ref.read busy)
      unless active (Event (prepare input) >>= start)
    pending = status <#> case _ of
      Pending -> true
      _ -> false
  onCleanup (Cleanup (Ref.write true busy *> invalidate))
  pure { pending, status, submit, run: \input _ -> submit input }
