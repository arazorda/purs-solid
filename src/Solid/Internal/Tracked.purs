-- | Internal: not part of the public API.
module Solid.Internal.Tracked
  ( Accessor
  , Async
  , Memo(..)
  , class Tracked
  , initialImpl
  , toAccessor
  , fromAccessor
  ) where

import Prelude

import Data.Function.Uncurried (Fn2, runFn2)
import Data.HeytingAlgebra (ff, implies, tt)
import Effect (Effect)
import Unsafe.Coerce (unsafeCoerce)

-- | A reactive value: read inside a tracked computation, it subscribes it.
foreign import data Accessor :: Type -> Type

type role Accessor representational

-- | A reactive value that may not have loaded yet. It can't be read directly
-- | with `getCommitted`. Render it with `Solid.Control.await` or wait with
-- | `Solid.Async.resolve`.
foreign import data Async :: Type -> Type

type role Async representational

-- | No public conversion back into an unrestricted accessor.
newtype Memo (s :: Type) (f :: Type -> Type) a = Memo (f a)

type role Memo nominal nominal nominal

derive newtype instance Functor f => Functor (Memo s f)
derive newtype instance Apply f => Apply (Memo s f)
derive newtype instance Applicative f => Applicative (Memo s f)
derive newtype instance Bind f => Bind (Memo s f)
derive newtype instance Monad f => Monad (Memo s f)
derive newtype instance Semigroup (f a) => Semigroup (Memo s f a)
derive newtype instance Monoid (f a) => Monoid (Memo s f a)
derive newtype instance HeytingAlgebra (f a) => HeytingAlgebra (Memo s f a)
derive newtype instance BooleanAlgebra (f a) => BooleanAlgebra (Memo s f a)

-- | Tracked computations preserve the distinction between `Accessor` and `Async`.
class Tracked :: (Type -> Type) -> Constraint
class Monad f <= Tracked f where
  toAccessor :: forall a. f a -> Accessor a
  fromAccessor :: forall a. Accessor a -> f a

instance Tracked Accessor where
  toAccessor = identity
  fromAccessor = identity

instance Tracked Async where
  toAccessor = unsafeCoerce
  fromAccessor = unsafeCoerce

foreign import mapImpl :: forall a b. Fn2 (a -> b) (Accessor a) (Accessor b)
foreign import applyImpl :: forall a b. Fn2 (Accessor (a -> b)) (Accessor a) (Accessor b)
foreign import pureImpl :: forall a. a -> Accessor a
foreign import bindImpl :: forall a b. Fn2 (Accessor a) (a -> Accessor b) (Accessor b)

instance Functor Accessor where
  map = runFn2 mapImpl

instance Apply Accessor where
  apply = runFn2 applyImpl

instance Applicative Accessor where
  pure = pureImpl

instance Bind Accessor where
  bind = runFn2 bindImpl

instance Monad Accessor

instance Semigroup a => Semigroup (Accessor a) where
  append a b = append <$> a <*> b

instance Monoid a => Monoid (Accessor a) where
  mempty = pure mempty

instance HeytingAlgebra a => HeytingAlgebra (Accessor a) where
  ff = pure ff
  tt = pure tt
  implies a b = implies <$> a <*> b
  conj a b = conj <$> a <*> b
  disj a b = disj <$> a <*> b
  not = map not

instance BooleanAlgebra a => BooleanAlgebra (Accessor a)

instance Functor Async where
  map = unsafeCoerce (runFn2 mapImpl)

instance Apply Async where
  apply = unsafeCoerce (runFn2 applyImpl)

instance Applicative Async where
  pure = unsafeCoerce pureImpl

instance Bind Async where
  bind = unsafeCoerce (runFn2 bindImpl)

instance Monad Async

instance Semigroup a => Semigroup (Async a) where
  append a b = append <$> a <*> b

instance Monoid a => Monoid (Async a) where
  mempty = pure mempty

instance HeytingAlgebra a => HeytingAlgebra (Async a) where
  ff = pure ff
  tt = pure tt
  implies a b = implies <$> a <*> b
  conj a b = conj <$> a <*> b
  disj a b = disj <$> a <*> b
  not = map not

instance BooleanAlgebra a => BooleanAlgebra (Async a)

foreign import initialImpl :: forall a. Accessor a -> Effect a
