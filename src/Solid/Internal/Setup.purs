-- | Internal.
module Solid.Internal.Setup
  ( Setup(..)
  , runSetup
  , class MonadReactive
  , liftReactive
  ) where

import Prelude

import Control.Monad.Rec.Class (class MonadRec)
import Effect (Effect)

-- | Code that runs once inside a reactive owner, such as a component body. It
-- | has no `MonadEffect` instance, so writing a signal in it is a type error.
newtype Setup a = Setup (Effect a)

derive newtype instance Functor Setup
derive newtype instance Apply Setup
derive newtype instance Applicative Setup
derive newtype instance Bind Setup
derive newtype instance Monad Setup
derive newtype instance MonadRec Setup

runSetup :: forall a. Setup a -> Effect a
runSetup (Setup effect) = effect

-- | `Effect` and `Setup`, which can both create signals and stores.
class Monad m <= MonadReactive m where
  liftReactive :: forall a. Effect a -> m a

instance MonadReactive Effect where
  liftReactive = identity

instance MonadReactive Setup where
  liftReactive = Setup
