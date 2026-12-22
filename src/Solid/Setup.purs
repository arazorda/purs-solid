-- | Component bodies and other code that runs inside a reactive owner.
module Solid.Setup
  ( module Exports
  , liftSetup
  , newRef
  , onCleanup
  , onSettled
  , createRoot
  , Owner
  , getOwner
  , runWithOwner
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

-- | Runs `body` in a new owner, passing it the effect that disposes it.
createRoot :: forall m a. MonadReactive m => (Effect Unit -> Setup a) -> m a
createRoot body = liftReactive (runEffectFn1 createRootImpl (mkEffectFn1 (runSetup <<< body)))

foreign import data Owner :: Type

getOwner :: Setup Owner
getOwner = Setup getOwnerImpl

-- | Runs setup code under a captured owner, e.g. from an async callback.
runWithOwner :: forall a. Owner -> Setup a -> Effect a
runWithOwner owner = runEffectFn2 runWithOwnerImpl owner <<< runSetup

foreign import onCleanupImpl :: EffectFn1 (Effect Unit) Unit
foreign import onSettledImpl :: EffectFn1 (Effect (Effect Unit)) Unit
foreign import createRootImpl :: forall a. EffectFn1 (EffectFn1 (Effect Unit) a) a
foreign import getOwnerImpl :: Effect Owner
foreign import runWithOwnerImpl :: forall a. EffectFn2 Owner (Effect a) a
