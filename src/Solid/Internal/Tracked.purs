-- | Internal.
module Solid.Internal.Tracked
  ( Accessor
  , Async(..)
  , class Tracked
  , toAccessor
  , fromAccessor
  ) where

import Prelude

import Data.Function.Uncurried (Fn2, runFn2)

-- | A reactive value: reading it inside a tracked computation subscribes that
-- | computation.
foreign import data Accessor :: Type -> Type

type role Accessor representational

foreign import mapImpl :: forall a b. Fn2 (a -> b) (Accessor a) (Accessor b)
foreign import applyImpl :: forall a b. Fn2 (Accessor (a -> b)) (Accessor a) (Accessor b)
foreign import pureImpl :: forall a. a -> Accessor a
foreign import bindImpl :: forall a b. Fn2 (Accessor a) (a -> Accessor b) (Accessor b)

instance Functor Accessor where
  map f = runFn2 mapImpl f

instance Apply Accessor where
  apply f = runFn2 applyImpl f

instance Applicative Accessor where
  pure = pureImpl

instance Bind Accessor where
  bind a = runFn2 bindImpl a

instance Monad Accessor

-- | A reactive value that may not have loaded yet, so it can't be read
-- | directly: show it with `Solid.Control.await` or wait for it with
-- | `Solid.Async.resolve`.
newtype Async a = Async (Accessor a)

derive newtype instance Functor Async
derive newtype instance Apply Async
derive newtype instance Applicative Async

instance Bind Async where
  bind (Async a) f = Async (a >>= f >>> toAccessor)

instance Monad Async

-- | `Accessor` and `Async`.
class Tracked :: (Type -> Type) -> Constraint
class Monad f <= Tracked f where
  toAccessor :: forall a. f a -> Accessor a
  fromAccessor :: forall a. Accessor a -> f a

instance Tracked Accessor where
  toAccessor = identity
  fromAccessor = identity

instance Tracked Async where
  toAccessor (Async a) = a
  fromAccessor = Async
