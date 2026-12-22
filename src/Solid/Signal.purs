-- | Signals are the writable sources of the reactive graph. `map` and `do`
-- | derive new accessors. Writes show up after the next flush.
module Solid.Signal
  ( module Exports
  , Setter
  , Signal
  , SignalOptions
  , createSignal
  , createSignalWith
  , createOptimistic
  , createOptimisticFrom
  , get
  , sample
  , untrack
  , set
  , modify
  ) where

import Prelude

import Data.Tuple.Nested (type (/\), (/\))
import Effect (Effect)
import Effect.Class (class MonadEffect, liftEffect)
import Effect.Uncurried (EffectFn1, EffectFn2, runEffectFn1, runEffectFn2)
import Prim.Row as Row
import Solid.Internal.Equality (Equality)
import Solid.Internal.Equality (Equality, alwaysNotify, customEquals, eqEquality) as Exports
import Solid.Internal.Setup (class MonadReactive, Setup(..), liftReactive)
import Solid.Internal.Tracked (class Tracked, Accessor, fromAccessor, toAccessor)
import Solid.Internal.Tracked (class Tracked, Accessor, Async) as Exports

foreign import data Setter :: Type -> Type

type Signal a = Accessor a /\ Setter a

type SignalOptions a =
  ( name :: String
  , equals :: Equality a
  , ownedWrite :: Boolean
  , unobserved :: Effect Unit
  )

createSignal :: forall m a. MonadReactive m => a -> m (Signal a)
createSignal = createSignalWith {}

-- | Takes any subset of `SignalOptions`.
createSignalWith
  :: forall m a given missing
   . MonadReactive m
  => Row.Union given missing (SignalOptions a)
  => { | given }
  -> a
  -> m (Signal a)
createSignalWith options initial = liftReactive (toSignal <$> runEffectFn2 createSignalImpl options initial)

-- | A signal whose writes revert when the `Solid.Action` that made them settles.
createOptimistic :: forall m a. MonadReactive m => a -> m (Signal a)
createOptimistic initial = liftReactive (toSignal <$> runEffectFn1 createOptimisticImpl initial)

-- | Follows `source`, with writes that revert like `createOptimistic`'s.
createOptimisticFrom :: forall f a. Tracked f => f a -> Setup (f a /\ Setter a)
createOptimisticFrom source = Setup do
  parts <- runEffectFn1 createOptimisticFromImpl (toAccessor source)
  pure (fromAccessor parts.get /\ parts.set)

type Parts a = { get :: Accessor a, set :: Setter a }

toSignal :: forall a. Parts a -> Signal a
toSignal parts = parts.get /\ parts.set

foreign import createSignalImpl :: forall options a. EffectFn2 { | options } a (Parts a)
foreign import createOptimisticImpl :: forall a. EffectFn1 a (Parts a)
foreign import createOptimisticFromImpl :: forall a. EffectFn1 (Accessor a) (Parts a)

-- | Reads the current value without subscribing.
foreign import get :: forall a. Accessor a -> Effect a

-- | Reads the current value during setup. For initial values only: pass the
-- | accessor on for anything that should stay reactive.
sample :: forall a. Accessor a -> Setup a
sample = Setup <<< get <<< untrack

foreign import untrack :: forall a. Accessor a -> Accessor a

set :: forall m a. MonadEffect m => Setter a -> a -> m Unit
set setter = modify setter <<< const

modify :: forall m a. MonadEffect m => Setter a -> (a -> a) -> m Unit
modify setter = liftEffect <<< runEffectFn2 modifyImpl setter

foreign import modifyImpl :: forall a. EffectFn2 (Setter a) (a -> a) Unit
