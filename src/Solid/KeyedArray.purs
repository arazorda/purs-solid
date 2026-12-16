-- | Ordered rows with validated, cached keys. Duplicate input is rejected
-- | before any view, projection or store update can consume it.
module Solid.KeyedArray
  ( module Exports
  , DuplicateKey(..)
  , fromArray
  , insert
  , remove
  , update
  , sortBy
  , reference
  , deref
  , toArray
  , keys
  , filter
  , null
  ) where

import Prelude

import Data.Array as Array
import Data.Either (Either(..))
import Data.Function.Uncurried (Fn4, runFn4)
import Data.Symbol (class IsSymbol)
import Prim.Row as Row
import Record as Record
import Solid.Internal.Identity (class StableIdentity, Entry, KeyedArray(..), Reference(..), entries)
import Solid.Internal.Identity (class StableIdentity, KeyedArray, Reference) as Exports
import Solid.Internal.Scope (class CanWrite, write)
import Type.Proxy (Proxy(..))

newtype DuplicateKey k = DuplicateKey k

derive newtype instance Eq k => Eq (DuplicateKey k)
derive newtype instance Show k => Show (DuplicateKey k)

fromArray
  :: forall @field k row rest
   . IsSymbol field
  => Row.Cons field k rest row
  => Row.Lacks field rest
  => StableIdentity k
  => Array (Record row)
  -> Either (DuplicateKey k) (KeyedArray field k (Record row))
fromArray values = runFn4 validate (Left <<< DuplicateKey) (Right <<< KeyedArray project) project values
  where
  project = Record.get (Proxy :: Proxy field)

insert :: forall field k a. a -> KeyedArray field k a -> Either (DuplicateKey k) (KeyedArray field k a)
insert value (KeyedArray project rows) =
  let
    key = project value
  in
    if Array.any (same key <<< _.key) rows then Left (DuplicateKey key)
    else Right (KeyedArray project (Array.snoc rows { key, value }))

remove :: forall field k a. k -> KeyedArray field k a -> KeyedArray field k a
remove key (KeyedArray project rows) = KeyedArray project (Array.filter (not <<< same key <<< _.key) rows)

-- A patch must be a subset of the row and cannot contain its identity.
update
  :: forall field k row patch rest
   . Row.Lacks field patch
  => Row.Union patch rest row
  => k
  -> Record patch
  -> KeyedArray field k (Record row)
  -> KeyedArray field k (Record row)
update key patch (KeyedArray project rows) = KeyedArray project (map change rows)
  where
  change row
    | same key row.key = row { value = applyPatch patch row.value }
    | otherwise = row

sortBy :: forall field k a. (a -> a -> Ordering) -> KeyedArray field k a -> KeyedArray field k a
sortBy compareRows (KeyedArray project rows) =
  KeyedArray project (Array.sortBy (\a b -> compareRows a.value b.value) rows)

foreign import same :: forall k. k -> k -> Boolean
foreign import applyPatch :: forall patch row. Record patch -> Record row -> Record row

-- Allocate once at row creation, outside any tracked computation.
reference :: forall m a. CanWrite m => a -> m (Reference a)
reference value = write (map Reference (pure value))

deref :: forall a. Reference a -> a
deref (Reference a) = a

foreign import validate :: forall a k result. Fn4 (k -> result) (Array (Entry k a) -> result) (a -> k) (Array a) result

toArray :: forall field k a. KeyedArray field k a -> Array a
toArray = map _.value <<< entries

keys :: forall field k a. KeyedArray field k a -> Array k
keys = map _.key <<< entries

filter :: forall field k a. (a -> Boolean) -> KeyedArray field k a -> KeyedArray field k a
filter keep (KeyedArray project rows) = KeyedArray project (Array.filter (keep <<< _.value) rows)

null :: forall field k a. KeyedArray field k a -> Boolean
null = Array.null <<< entries
