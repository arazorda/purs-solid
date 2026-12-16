-- | Ordered rows with validated, cached keys. Duplicate input is rejected
-- | before any view, projection or store update can consume it.
module Solid.KeyedArray
  ( module Exports
  , DuplicateKey(..)
  , fromArray
  , insert
  , remove
  , update
  , modify
  , lookup
  , length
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
import Data.Function.Uncurried (Fn3, Fn4, runFn3, runFn4)
import Data.Maybe (Maybe)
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
-- Returns the original array unchanged if the key is absent.
update
  :: forall field k row patch rest
   . Row.Lacks field patch
  => Row.Union patch rest row
  => k
  -> Record patch
  -> KeyedArray field k (Record row)
  -> KeyedArray field k (Record row)
update key patch = modify key (const patch)

-- | Derive a key-preserving patch from the current row.
modify
  :: forall field k row patch rest
   . Row.Lacks field patch
  => Row.Union patch rest row
  => k
  -> (Record row -> Record patch)
  -> KeyedArray field k (Record row)
  -> KeyedArray field k (Record row)
modify key makePatch (KeyedArray project rows) =
  KeyedArray project (runFn3 updateRowImpl key makePatch rows)

lookup :: forall field k a. k -> KeyedArray field k a -> Maybe a
lookup key (KeyedArray _ rows) = _.value <$> Array.find (same key <<< _.key) rows

length :: forall field k a. KeyedArray field k a -> Int
length = Array.length <<< entries

sortBy :: forall field k a. (a -> a -> Ordering) -> KeyedArray field k a -> KeyedArray field k a
sortBy compareRows (KeyedArray project rows) =
  KeyedArray project (Array.sortBy (\a b -> compareRows a.value b.value) rows)

foreign import same :: forall k. k -> k -> Boolean
foreign import updateRowImpl :: forall k row patch. Fn3 k (Record row -> Record patch) (Array (Entry k (Record row))) (Array (Entry k (Record row)))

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
