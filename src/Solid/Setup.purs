-- | Component bodies and other code that runs inside a reactive owner.
module Solid.Setup
  ( module Exports
  , liftSetup
  , newRef
  , onCleanup
  , onSettled
  , onSettled_
  , onSettledEffect
  , onFlush
  , createRoot
  , Owner
  , getOwner
  , runWithOwner
  , isDisposed
  ) where

import Prelude

import Effect (Effect)
import Effect.Ref (Ref)
import Effect.Ref as Ref
import Effect.Uncurried (EffectFn1, EffectFn2, mkEffectFn1, runEffectFn1, runEffectFn2)
import Solid.Internal.Setup (Setup(..), class MonadReactive, liftReactive, runSetup)
import Solid.Internal.Setup (Setup, class MonadReactive) as Exports

-- | Runs an effect during setup. Writing a signal here is an error the types
-- | can't see; Solid's dev build reports it.
liftSetup :: forall a. Effect a -> Setup a
liftSetup = Setup

-- | A mutable value that nothing tracks.
newRef :: forall a. a -> Setup (Ref a)
newRef = Setup <<< Ref.new

-- | Runs when the owner is disposed or re-runs.
onCleanup :: Effect Unit -> Setup Unit
onCleanup = Setup <<< runEffectFn1 onCleanupImpl

-- | Runs in the browser once the owner's view has rendered and its async work
-- | is done. The returned effect is its cleanup.
onSettled :: Effect (Effect Unit) -> Setup Unit
onSettled = Setup <<< runEffectFn1 onSettledImpl

-- | `onSettled` without a cleanup.
onSettled_ :: Effect Unit -> Setup Unit
onSettled_ effect = onSettled (effect $> pure unit)

-- | Schedules an effect to run once the current transition or action settles,
-- | from an event handler or other `Effect`.
onSettledEffect :: Effect Unit -> Effect Unit
onSettledEffect = runEffectFn1 onSettledEffectImpl

-- | Runs right after the pending flush finishes, without joining a held
-- | transition. Call from event handlers or effects, not during setup.
onFlush :: Effect Unit -> Effect Unit
onFlush = runEffectFn1 onFlushImpl

-- | Runs `body` in a new owner, passing it the effect that disposes it.
createRoot :: forall m a. MonadReactive m => (Effect Unit -> Setup a) -> m a
createRoot body = liftReactive (runEffectFn1 createRootImpl (mkEffectFn1 (runSetup <<< body)))

foreign import data Owner :: Type

getOwner :: Setup Owner
getOwner = Setup getOwnerImpl

-- | Runs setup code under a captured owner, e.g. from an async callback.
runWithOwner :: forall a. Owner -> Setup a -> Effect a
runWithOwner owner = runEffectFn2 runWithOwnerImpl owner <<< runSetup

-- | Whether an owner has been disposed.
isDisposed :: Owner -> Effect Boolean
isDisposed = runEffectFn1 isDisposedImpl

foreign import onCleanupImpl :: EffectFn1 (Effect Unit) Unit
foreign import onSettledImpl :: EffectFn1 (Effect (Effect Unit)) Unit
foreign import onSettledEffectImpl :: EffectFn1 (Effect Unit) Unit
foreign import onFlushImpl :: EffectFn1 (Effect Unit) Unit
foreign import createRootImpl :: forall a. EffectFn1 (EffectFn1 (Effect Unit) a) a
foreign import getOwnerImpl :: Effect Owner
foreign import runWithOwnerImpl :: forall a. EffectFn2 Owner (Effect a) a
foreign import isDisposedImpl :: EffectFn1 Owner Boolean
