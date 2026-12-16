-- | Validated local edits or revision-checked server snapshots.
module Solid.Collection
  ( Collection
  , Local
  , Versioned
  , collection
  , rows
  , patch
  , modifyRow
  , insert
  , remove
  , filterRows
  , Snapshot
  , CollectionRevision
  , Patch
  , snapshot
  , changes
  , versionedCollection
  , revision
  , applyChanges
  , Result(..)
  ) where

import Prelude

import Data.Either (Either(..))
import Data.Either as Either
import Data.Function.Uncurried (Fn3, Fn5, Fn9, runFn3, runFn5, runFn9)
import Data.Tuple.Nested ((/\))
import Effect (Effect)
import Prim.Row as Row
import Solid.Internal.Identity (Entry, entries)
import Solid.Internal.Revision (Revision(..))
import Solid.Internal.Scope (class CanWrite, write)
import Solid.Internal.Setup (class MonadReactive)
import Solid.KeyedArray (DuplicateKey, KeyedArray)
import Solid.KeyedArray as Keyed
import Solid.Signal (Accessor, Setter, Signal, createSignal)

data Local
data Versioned
data Result = Applied | Stale | Conflict

derive instance Eq Result
instance Show Result where
  show Applied = "Applied"
  show Stale = "Stale"
  show Conflict = "Conflict"

foreign import data KeySet :: Type -> Type
foreign import emptyKeySet :: forall k. Unit -> KeySet k

type CollectionRevision field k a = Revision (KeyedArray field k a)

type State field k a = { rows :: KeyedArray field k a, revision :: CollectionRevision field k a, retired :: KeySet k }
newtype Collection (mode :: Type) field k a = Collection (Signal (State field k a))

type role Collection nominal nominal nominal nominal

collection :: forall @field k a m. MonadReactive m => KeyedArray field k a -> m (Collection Local field k a)
collection initial = Collection <$> createSignal { rows: initial, retired: emptyKeySet unit, revision: Revision 0 }

rows :: forall mode field k a. Collection mode field k a -> Accessor (KeyedArray field k a)
rows (Collection (read /\ _)) = _.rows <$> read

-- | Modify the latest pending state, even when several edits share one event.
-- | Skips notifications when the key is absent.
patch
  :: forall m field k row fields rest
   . CanWrite m
  => Row.Lacks field fields
  => Row.Union fields rest row
  => Collection Local field k (Record row)
  -> k
  -> Record fields
  -> m Unit
patch target key fields = modifyRow target key (const fields)

-- | Derive a key-preserving patch from the current row.
modifyRow
  :: forall m field k row fields rest
   . CanWrite m
  => Row.Lacks field fields
  => Row.Union fields rest row
  => Collection Local field k (Record row)
  -> k
  -> (Record row -> Record fields)
  -> m Unit
modifyRow (Collection (_ /\ setter)) key makePatch =
  write (runFn3 updateCollectionImpl setter (Keyed.modify key makePatch) entries)

insert :: forall m field k a. CanWrite m => Collection Local field k a -> a -> m (Either (DuplicateKey k) Unit)
insert (Collection (_ /\ setter)) value =
  write (runFn5 insertImpl setter (Keyed.insert value) Either.either Left Right)

remove :: forall m field k a. CanWrite m => Collection Local field k a -> k -> m Unit
remove (Collection (_ /\ setter)) key =
  write (runFn3 updateCollectionImpl setter (Keyed.remove key) entries)

filterRows :: forall m field k a. CanWrite m => Collection Local field k a -> (a -> Boolean) -> m Unit
filterRows (Collection (_ /\ setter)) keep =
  write (runFn3 updateCollectionImpl setter (Keyed.filter keep) entries)

data Snapshot field k a = Snapshot (CollectionRevision field k a) (KeyedArray field k a)
data Patch field k a = Patch (CollectionRevision field k a) (Snapshot field k a)

snapshot :: forall field k a. CollectionRevision field k a -> KeyedArray field k a -> Snapshot field k a
snapshot = Snapshot

changes :: forall field k a. CollectionRevision field k a -> Snapshot field k a -> Patch field k a
changes = Patch

versionedCollection :: forall m field k a. MonadReactive m => Snapshot field k a -> m (Collection Versioned field k a)
versionedCollection (Snapshot version initial) = Collection <$> createSignal { rows: initial, retired: emptyKeySet unit, revision: version }

revision :: forall field k a. Collection Versioned field k a -> Accessor (CollectionRevision field k a)
revision (Collection (read /\ _)) = _.revision <$> read

-- | A patch carries the base revision and a checked replacement snapshot.
-- | Retired IDs cannot silently acquire a different identity in this lifetime.
-- | Rejected patches keep the previous state reference and do not notify readers.
applyChanges :: forall m field k a. CanWrite m => Collection Versioned field k a -> Patch field k a -> m Result
applyChanges (Collection (_ /\ setter)) (Patch base (Snapshot next incoming)) =
  write (runFn9 applyChangesImpl setter base next incoming (Keyed.keys incoming) Applied Stale Conflict Keyed.keys)

foreign import applyChangesImpl
  :: forall field k a
   . Fn9
       (Setter (State field k a))
       (CollectionRevision field k a)
       (CollectionRevision field k a)
       (KeyedArray field k a)
       (Array k)
       Result
       Result
       Result
       (KeyedArray field k a -> Array k)
       (Effect Result)

foreign import insertImpl
  :: forall field k a
   . Fn5
       (Setter (State field k a))
       (KeyedArray field k a -> Either (DuplicateKey k) (KeyedArray field k a))
       (forall x y z. (x -> z) -> (y -> z) -> Either x y -> z)
       (forall x y. x -> Either x y)
       (forall x y. y -> Either x y)
       (Effect (Either (DuplicateKey k) Unit))

foreign import updateCollectionImpl
  :: forall field k a
   . Fn3
       (Setter (State field k a))
       (KeyedArray field k a -> KeyedArray field k a)
       (KeyedArray field k a -> Array (Entry k a))
       (Effect Unit)
