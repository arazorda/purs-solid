module Solid.Lifecycle
  ( onCleanup
  , onSettled
  , onSettled_
  ) where

import Prelude

import Effect (Effect)
import Effect.Uncurried (EffectFn1, runEffectFn1)
import Solid.Internal.Scope (registerSettled, Cleanup(..))
import Solid.Internal.Setup (Setup, SetupFor(..))
import Solid.Scope (Settled)

-- | Runs when the current owner is disposed or re-runs. Cleanups run in reverse
-- | registration order. This is an owned scope, so avoid reactive writes
-- | and actions here. For browser subscriptions, use `onSettled`.
onCleanup :: Cleanup Unit -> Setup Unit
onCleanup (Cleanup cleanup) = Setup (runEffectFn1 onCleanupImpl cleanup)

foreign import onCleanupImpl :: EffectFn1 (Effect Unit) Unit

-- | Runs once the current owner's subtree has rendered with no async work
-- | pending, in the browser only; the server registers it without running it.
-- | Managed subscriptions belong to this mount.
onSettled :: Settled Unit -> Setup Unit
onSettled = registerSettled

onSettled_ :: Settled Unit -> Setup Unit
onSettled_ = onSettled
