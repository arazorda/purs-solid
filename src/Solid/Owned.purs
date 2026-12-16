-- | Owner-bound operations for Component.scoped. Handles retain their
-- | region through mapping, scheduling, and DOM event dispatch.
module Solid.Owned (signal, async, asyncFrom, isPending, projection, asyncProjection, reaction, onSettled, subscribe, elementRef) where

import Prelude

import Data.Either (Either)
import Data.Maybe (Maybe(..))
import Data.Tuple.Nested ((/\))
import Effect.Exception (Error)
import Effect.Ref as Ref
import Solid.Async as Async
import Solid.Internal.Memo (guardSignal)
import Solid.Internal.Scope (EventFor(..), Load, Sink(..), Cleanup(..), registerSettled)
import Solid.Internal.Setup (Owned(..), SetupFor(..))
import Solid.Internal.Tracked (class Tracked, Accessor, Async, Memo(..))
import Solid.Lifecycle (onCleanup)
import Solid.Reactivity as Reactive
import Solid.Scope as Scope
import Solid.Signal as Signal
import Solid.Store as Store

signal
  :: forall s a
   . a
  -> Owned s
       { value :: Memo s Accessor a, set :: a -> EventFor s Unit, modify :: (a -> a) -> EventFor s Unit }
signal initial = Owned do
  value /\ setter <- Signal.createSignal initial >>= guardSignal
  pure { value: Memo value, set: Signal.set setter, modify: Signal.modify_ setter }

async :: forall s a. Accessor (Load a) -> Owned s { data :: Memo s Async a, refresh :: EventFor s Unit }
async input = Owned do
  value /\ target <- Async.createAsync input
  pure { data: Memo value, refresh: Async.refresh target }

asyncFrom :: forall s a. Memo s Async (Load a) -> Owned s { data :: Memo s Async a, refresh :: EventFor s Unit }
asyncFrom (Memo input) = Owned do
  value /\ target <- Async.createAsyncFrom input
  pure { data: Memo value, refresh: Async.refresh target }

isPending :: forall s f a. Tracked f => Memo s f a -> Memo s Accessor Boolean
isPending (Memo input) = Memo (Async.isPending input)

projection :: forall s a. Store.StoreObject a => Store.StoreValue a => Accessor (Store.Update a) -> a -> Owned s (Memo s Accessor a)
projection input seed = Owned (Memo <<< Store.value <$> Store.createProjection input seed)

asyncProjection :: forall s a. Store.StoreObject a => Store.StoreValue a => Accessor (Load (Store.Update a)) -> a -> Owned s { data :: Memo s Async a, refresh :: EventFor s Unit }
asyncProjection input seed = Owned do
  store /\ target <- Store.createProjectionAsync input seed
  pure { data: Memo (Store.value store), refresh: Async.refresh target }

reaction :: forall s f a. Tracked f => Sink Unit -> Owned s (Memo s f a -> EventFor s Unit)
reaction invalidate = Owned do
  handle <- Reactive.createReaction invalidate
  pure \(Memo value) -> Event (Reactive.track handle value)

-- | Register event sources in the same component region as their callbacks.
onSettled :: forall s. Scope.SettledFor s Unit -> Owned s Unit
onSettled = Owned <<< registerSettled

subscribe :: forall s a. Load a -> (Either Error a -> EventFor s Unit) -> Owned s Unit
subscribe work respond = onSettled (Scope.subscribe work respond)

-- | No raw element read. The reference is cleared when its owner leaves.
elementRef
  :: forall s element
   . Owned s
       { ref :: element -> Sink Unit, withElement :: (element -> Sink Unit) -> EventFor s Unit }
elementRef = Owned do
  current <- Setup (Ref.new Nothing)
  onCleanup (Cleanup (Ref.write Nothing current))
  let
    ref node = Sink (Ref.write (Just node) current)
    withElement use = Event $ Ref.read current >>= case _ of
      Nothing -> pure unit
      Just node -> case use node of Sink work -> work
  pure { ref, withElement }
