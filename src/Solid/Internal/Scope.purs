module Solid.Internal.Scope where

import Prelude

import Effect (Effect)
import Effect.Aff (Aff)
import Solid.Internal.Action (Action, liftActionEffect)

-- Only these contexts can run signal writes. No general lift into a sink.
class Monad m <= CanWrite m where
  write :: forall a. Effect a -> m a

instance CanWrite Effect where
  write = identity

instance CanWrite Action where
  write = liftActionEffect

newtype Sink a = Sink (Effect a)

derive newtype instance Functor Sink
derive newtype instance Apply Sink
derive newtype instance Applicative Sink
derive newtype instance Bind Sink
derive newtype instance Monad Sink

newtype Cleanup a = Cleanup (Effect a)

derive newtype instance Functor Cleanup
derive newtype instance Apply Cleanup
derive newtype instance Applicative Cleanup
derive newtype instance Bind Cleanup
derive newtype instance Monad Cleanup

newtype Load a = Load (Aff a)

derive newtype instance Functor Load
derive newtype instance Apply Load
derive newtype instance Applicative Load
derive newtype instance Bind Load
derive newtype instance Monad Load
