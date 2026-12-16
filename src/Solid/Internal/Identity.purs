-- | Internal: not part of the public API.
module Solid.Internal.Identity
  ( class StableIdentity
  , Reference(..)
  , KeyedArray(..)
  , Entry
  , entries
  ) where

import Data.Newtype (class Newtype)
import Solid.Internal.Id (Id)
import Prim.TypeError (class Fail, Above, Quote, Text)
import Solid.Internal.Store (AsyncStore, Store)

-- | Values that stay `===` when a list is recomputed, so a list keyed by its
-- | items keeps each row: primitives and store cursors.
class StableIdentity :: Type -> Constraint
class StableIdentity a

instance StableIdentity Int
else instance StableIdentity (Id entity)
else instance StableIdentity Number
else instance StableIdentity String
else instance StableIdentity Boolean
else instance StableIdentity Char
else instance StableIdentity (Store a)
else instance StableIdentity (AsyncStore a)
else instance
  Fail
    ( Above (Text "Rows keyed by identity (===) are rebuilt whenever a ")
        ( Above (Quote (Record a))
            ( Text
                " is rebuilt. Key by a field (fromArray @\"id\"), render Store.items, or use forEachByReference when the list keeps the same values."
            )
        )
    ) =>
  StableIdentity (Record a)
else instance (Newtype a b, StableIdentity b) => StableIdentity a

-- Only Solid.KeyedArray constructs these. Store reconciliation also needs
-- the projection for existing rows in the destination store.
type Entry k a = { key :: k, value :: a }

data Reference a = Reference a

type role Reference nominal

data KeyedArray (field :: Symbol) k a = KeyedArray (a -> k) (Array (Entry k a))

type role KeyedArray nominal nominal nominal

entries :: forall field k a. KeyedArray field k a -> Array (Entry k a)
entries (KeyedArray _ rows) = rows
