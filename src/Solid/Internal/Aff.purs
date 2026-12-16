-- | Internal: not part of the public API.
module Solid.Internal.Aff
  ( AffPromise
  , start
  , affPromise
  ) where

import Prelude

import Data.Either (either)
import Effect (Effect)
import Effect.Aff (Aff, killFiber, launchAff_, runAff)
import Effect.Exception (Error, error)

-- | Runs an `Aff` as the promise Solid waits on, killing its fiber when the
-- | computation is cleaned up first. Called from FFI as `(aff, settle)`.
foreign import data AffPromise :: Type

affPromise :: AffPromise
affPromise = affPromiseImpl start

start :: forall a. Aff a -> (a -> Effect Unit) -> (Error -> Effect Unit) -> Effect (Effect Unit)
start aff onValue onError = do
  fiber <- runAff (either onError onValue) aff
  pure (launchAff_ (killFiber (error "purs-solid: superseded async work") fiber))

foreign import affPromiseImpl
  :: (forall a. Aff a -> (a -> Effect Unit) -> (Error -> Effect Unit) -> Effect (Effect Unit))
  -> AffPromise
