-- | Internal: not part of the public API.
module Solid.Internal.Setup
  ( Setup
  , SetupFor(..)
  , runSetup
  , class MonadReactive
  , liftReactive
  ) where

import Prelude

import Control.Monad.Rec.Class (class MonadRec)
import Effect (Effect)
import Solid.Internal.View (Universal)

-- | Code that runs inside a reactive owner: a component body, a `createRoot`
-- | body, a list-item mapper.
newtype SetupFor (env :: Type) a = Setup (Effect a)

type role SetupFor nominal nominal

type Setup = SetupFor Universal

derive newtype instance Functor (SetupFor env)
derive newtype instance Apply (SetupFor env)
derive newtype instance Applicative (SetupFor env)
derive newtype instance Bind (SetupFor env)
derive newtype instance Monad (SetupFor env)
derive newtype instance MonadRec (SetupFor env)
derive newtype instance Semigroup a => Semigroup (SetupFor env a)
derive newtype instance Monoid a => Monoid (SetupFor env a)

runSetup :: forall env a. SetupFor env a -> Effect a
runSetup (Setup effect) = effect

-- | Signals may be allocated during setup, in an event or in ordinary Effect.
class Monad m <= MonadReactive m where
  liftReactive :: forall a. Effect a -> m a

instance MonadReactive Effect where
  liftReactive = identity

instance MonadReactive (SetupFor env) where
  liftReactive = Setup
