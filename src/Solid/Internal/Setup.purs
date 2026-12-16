-- | Internal: not part of the public API.
module Solid.Internal.Setup
  ( Setup
  , Routed
  , RouteSetup
  , SetupFor(..)
  , Owned(..)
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

-- Only the router can run this environment. Ordinary Setup lifts into it.
data Routed
type RouteSetup = SetupFor Routed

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

-- | A component introduces a fresh region at each mount.
newtype Owned (s :: Type) a = Owned (Setup a)

type role Owned nominal nominal

derive newtype instance Functor (Owned s)
derive newtype instance Apply (Owned s)
derive newtype instance Applicative (Owned s)
derive newtype instance Bind (Owned s)
derive newtype instance Monad (Owned s)
derive newtype instance MonadReactive (Owned s)
