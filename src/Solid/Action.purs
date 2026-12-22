-- | An action is an async mutation that runs as one transaction: its writes
-- | show together when it finishes, and its optimistic writes
-- | (`Solid.Signal.createOptimistic`, `Solid.Store.createOptimisticStore`)
-- | show at once and revert when it finishes.
module Solid.Action
  ( Action
  , action
  ) where

import Prelude

import Control.Promise (Promise, fromAff, toAffE)
import Effect (Effect)
import Effect.Aff (Aff)
import Effect.Aff.Class (class MonadAff)
import Effect.Class (class MonadEffect)
import Effect.Uncurried (EffectFn1, runEffectFn1)

-- | Write with `set` or `liftEffect`, wait with `liftAff`.
foreign import data Action :: Type -> Type

foreign import pureImpl :: forall a. a -> Action a
foreign import bindImpl :: forall a b. Action a -> (a -> Action b) -> Action b
foreign import liftEffectImpl :: forall a. Effect a -> Action a
foreign import awaitImpl :: forall a. Effect (Promise a) -> Action a

instance Functor Action where
  map = liftM1

instance Apply Action where
  apply = ap

instance Applicative Action where
  pure = pureImpl

instance Bind Action where
  bind = bindImpl

instance Monad Action

instance MonadEffect Action where
  liftEffect = liftEffectImpl

instance MonadAff Action where
  liftAff = awaitImpl <<< fromAff

-- | Start it from an event handler with `launchAff_`. A write made just before
-- | it joins the transaction, unless you `Solid.Reactivity.flush` first.
action :: forall a. Action a -> Aff a
action = toAffE <<< runEffectFn1 actionImpl

foreign import actionImpl :: forall a. EffectFn1 (Action a) (Promise a)
