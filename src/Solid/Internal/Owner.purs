-- | Owners: the scopes that dispose reactive computations.
module Solid.Internal.Owner
  ( Owner
  , getOwner
  , runWithOwner
  ) where

import Prelude

import Data.Maybe (Maybe)
import Data.Nullable (Nullable, toMaybe)
import Effect (Effect)
import Effect.Uncurried (EffectFn2, runEffectFn2)
import Solid.Internal.Setup (Setup, SetupFor(..), runSetup)

foreign import data Owner :: Type

-- | The current owner. Total: `Setup` code always runs under one.
getOwner :: Setup Owner
getOwner = Setup getOwnerImpl

foreign import getOwnerImpl :: Effect Owner

-- | Runs `Setup` code under a captured owner, e.g. from an async callback.
-- | A disposed owner returns Nothing without running the callback.
runWithOwner :: forall a. Owner -> Setup a -> Effect (Maybe a)
runWithOwner owner setup = map _.value <<< toMaybe <$> runEffectFn2 runWithOwnerImpl owner (runSetup setup)

foreign import runWithOwnerImpl :: forall a. EffectFn2 Owner (Effect a) (Nullable { value :: a })
