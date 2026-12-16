-- | Ordered rows with validated, cached keys. Duplicate input is rejected
-- | before any view, projection or store update can consume it.
module Solid.KeyedArray
  ( module Exports
  , DuplicateKey(..)
  , keyedBy
  , toArray
  , keys
  , filter
  , null
  ) where

import Prelude

import Data.Array as Array
import Data.Either (Either(..))
import Data.Function.Uncurried (Fn4, runFn4)
import Solid.Internal.Identity (class StableIdentity, Entry, KeyedArray(..), entries)
import Solid.Internal.Identity (class StableIdentity, KeyedArray) as Exports

newtype DuplicateKey k = DuplicateKey k

derive newtype instance Eq k => Eq (DuplicateKey k)
derive newtype instance Show k => Show (DuplicateKey k)

keyedBy :: forall k a. StableIdentity k => (a -> k) -> Array a -> Either (DuplicateKey k) (KeyedArray k a)
keyedBy project values = runFn4 validate (Left <<< DuplicateKey) (Right <<< KeyedArray project) project values

foreign import validate :: forall a k result. Fn4 (k -> result) (Array (Entry k a) -> result) (a -> k) (Array a) result

toArray :: forall k a. KeyedArray k a -> Array a
toArray = map _.value <<< entries

keys :: forall k a. KeyedArray k a -> Array k
keys = map _.key <<< entries

filter :: forall k a. (a -> Boolean) -> KeyedArray k a -> KeyedArray k a
filter keep (KeyedArray project rows) = KeyedArray project (Array.filter (keep <<< _.value) rows)

null :: forall k a. KeyedArray k a -> Boolean
null = Array.null <<< entries
