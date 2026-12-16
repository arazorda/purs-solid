-- | Validated local edits or revision-checked server snapshots.
module Solid.Collection
  ( Collection
  , Local
  , Versioned
  , collection
  , rows
  , patch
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
import Data.Tuple.Nested ((/\))
import Prim.Row as Row
import Solid.Internal.Revision (Revision(..))
import Solid.Internal.Scope (class CanWrite)
import Solid.Internal.Setup (class MonadReactive)
import Solid.KeyedArray (KeyedArray)
import Solid.KeyedArray as Keyed
import Solid.Signal (Accessor, Signal, createSignal, modify, modify_)

data Local
data Versioned
data Result = Applied | Stale | Conflict

derive instance Eq Result
instance Show Result where
  show Applied = "Applied"
  show Stale = "Stale"
  show Conflict = "Conflict"

type CollectionRevision field k a = Revision (KeyedArray field k a)

type State field k a = { rows :: KeyedArray field k a, revision :: CollectionRevision field k a, retired :: Array k, result :: Result }
newtype Collection (mode :: Type) field k a = Collection (Signal (State field k a))

type role Collection nominal nominal nominal nominal

collection :: forall @field k a m. MonadReactive m => KeyedArray field k a -> m (Collection Local field k a)
collection initial = Collection <$> createSignal { rows: initial, retired: [], revision: Revision 0, result: Applied }

rows :: forall mode field k a. Collection mode field k a -> Accessor (KeyedArray field k a)
rows (Collection (read /\ _)) = _.rows <$> read

-- | Modify the latest pending state, even when several edits share one event.
patch
  :: forall m field k row fields rest
   . CanWrite m
  => Row.Lacks field fields
  => Row.Union fields rest row
  => Collection Local field k (Record row)
  -> k
  -> Record fields
  -> m Unit
patch (Collection (_ /\ write)) key fields = modify_ write \state ->
  state { rows = Keyed.update key fields state.rows }

data Snapshot field k a = Snapshot (CollectionRevision field k a) (KeyedArray field k a)
data Patch field k a = Patch (CollectionRevision field k a) (Snapshot field k a)

snapshot :: forall field k a. CollectionRevision field k a -> KeyedArray field k a -> Snapshot field k a
snapshot = Snapshot

changes :: forall field k a. CollectionRevision field k a -> Snapshot field k a -> Patch field k a
changes = Patch

versionedCollection :: forall m field k a. MonadReactive m => Snapshot field k a -> m (Collection Versioned field k a)
versionedCollection (Snapshot version initial) = Collection <$> createSignal { rows: initial, retired: [], revision: version, result: Applied }

revision :: forall field k a. Collection Versioned field k a -> Accessor (CollectionRevision field k a)
revision (Collection (read /\ _)) = _.revision <$> read

-- | A patch carries the base revision and a checked replacement snapshot.
-- | Retired IDs cannot silently acquire a different identity in this lifetime.
applyChanges :: forall m field k a. CanWrite m => Collection Versioned field k a -> Patch field k a -> m Result
applyChanges (Collection (_ /\ write)) (Patch base (Snapshot next incoming)) =
  _.result <$> modify write \state ->
    if base < state.revision then state { result = Stale }
    else if base /= state.revision || next <= base then state { result = Conflict }
    else
      let
        checked = reconcileKeys state.retired (Keyed.keys state.rows) (Keyed.keys incoming)
      in
        if checked.reused then state { result = Conflict }
        else { rows: incoming, revision: next, retired: checked.retired, result: Applied }

foreign import reconcileKeys :: forall k. Array k -> Array k -> Array k -> { reused :: Boolean, retired :: Array k }
