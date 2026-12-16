-- | Stores: nested reactive state. Records and arrays are tracked per field and
-- | element; every other type is atomic, stored as-is and replaced as a whole.
-- |
-- | ```purescript
-- | Store.update setState $ Store.at (key @"todos") (Store.push todo)
-- | ```
module Solid.Store
  ( module Collections
  , StoreSetter
  , module Exports
  , class StoreObject
  , createStore
  , Path
  , key
  , focus
  , focusKey
  , atKey
  , value
  , ready
  , items
  , snapshot
  , Update
  , update
  , at
  , set
  , modify
  , push
  , filter
  , atIndex
  , each
  , eachWhere
  , KeyedSetter
  , createKeyedStore
  , reconcileBy
  , reconcileKeyed
  , reconcileByPosition
  , createProjection
  , createProjectionAsync
  , createDerivedStore
  , createSelector
  , class SelectorKey
  , OptimisticStore
  , createOptimisticStore
  , createOptimisticProjection
  , createOptimisticProjectionAsync
  , updateOptimistic
  , affects
  ) where

import Prelude

import Data.Symbol (class IsSymbol, reflectSymbol)
import Data.Tuple.Nested ((/\), type (/\))
import Effect (Effect)
import Effect.Uncurried (EffectFn1, EffectFn2, EffectFn3, EffectFn4, runEffectFn1, runEffectFn2, runEffectFn3, runEffectFn4)
import Prim.Row as Row
import Prim.TypeError (class Fail, Text)
import Solid.Async (Refresh)
import Solid.Collection (Collection, Local, Versioned, collection, rows, patch, insert, remove, filterRows, modifyRow, Snapshot, CollectionRevision, Patch, changes, versionedCollection, revision, applyChanges, Result(..)) as Collections
import Solid.Internal.Aff (AffPromise, affPromise)
import Solid.Internal.Id (Id)
import Solid.Internal.Identity (KeyedArray(..), Entry)
import Solid.Internal.Optimistic (class MonadOptimistic, liftOptimistic)
import Solid.Internal.Optimistic (class MonadOptimistic) as Exports
import Solid.Internal.Scope (class CanWrite, write, Load)
import Solid.Internal.Setup (class MonadReactive, Setup, SetupFor(..), liftReactive)
import Solid.Internal.Store (class StoreValue, Cursor, AsyncStore, Preparer, Store, preparer)
import Solid.Internal.Store (Cursor, Store, AsyncStore, class StoreValue, class StoreFields) as Exports
import Solid.Internal.Tracked (class Tracked, Accessor, fromAccessor, toAccessor)
import Type.Proxy (Proxy(..))

foreign import data StoreSetter :: Type -> Type

class StoreObject :: Type -> Constraint
class StoreObject a

instance StoreObject (Record r)
else instance StoreObject (Array a)
else instance Fail (Text "A store must hold a record or an array; wrap other values in a record") => StoreObject a

-- | Works in `Effect` or `Setup` (stores need no owner). The initial value is
-- | never mutated.
createStore
  :: forall m s
   . MonadReactive m
  => StoreObject s
  => StoreValue s
  => s
  -> m (Store s /\ StoreSetter s)
createStore initial = liftReactive do
  parts <- runEffectFn2 createStoreImpl (preparer :: Preparer s) initial
  pure (parts.store /\ parts.setter)

foreign import createStoreImpl
  :: forall s
   . EffectFn2 (Preparer s) s { store :: Store s, setter :: StoreSetter s }

-- | A path to a field, built from record labels with `key` and composed with `>>>`.
newtype Path :: Type -> Type -> Type
newtype Path s a = Path (Array String)

type role Path nominal nominal

instance Semigroupoid Path where
  compose (Path inner) (Path outer) = Path (outer <> inner)

instance Category Path where
  identity = Path []

key :: forall @l r a tail. IsSymbol l => Row.Lacks "__proto__" r => Row.Cons l a tail r => Path (Record r) a
key = Path [ reflectSymbol (Proxy :: Proxy l) ]

focus :: forall f s a. Tracked f => Path s a -> Cursor f s -> Cursor f a
focus (Path keys) store = focusImpl keys store

foreign import focusImpl :: forall f s a. Array String -> Cursor f s -> Cursor f a

-- | `focusKey @"todos" store` is `focus (key @"todos") store`.
focusKey
  :: forall @l f r a tail. Tracked f => IsSymbol l => Row.Lacks "__proto__" r => Row.Cons l a tail r => Cursor f (Record r) -> Cursor f a
focusKey = focus (key @l)

-- | `atKey @"todos" change` is `at (key @"todos") change`.
atKey :: forall @l r a tail. IsSymbol l => Row.Lacks "__proto__" r => Row.Cons l a tail r => Update a -> Update (Record r)
atKey = at (key @l)

-- | Tracks the whole focused part; `focus` first to track less.
value :: forall f a. Tracked f => Cursor f a -> f a
value = fromAccessor <<< valueImpl

foreign import valueImpl :: forall f a. Cursor f a -> Accessor a

-- | Shallow readiness probe for an async store without walking every field.
ready :: forall f a. Tracked f => Cursor f a -> f Boolean
ready = fromAccessor <<< readyImpl

foreign import readyImpl :: forall f a. Cursor f a -> Accessor Boolean

-- | A cursor per element. Cursors keep their identity while an element stays in
-- | the array, so keyed list rendering reuses rows.
items :: forall f a. Tracked f => StoreObject a => Cursor f (Array a) -> f (Array (Cursor f a))
items = fromAccessor <<< itemsImpl

foreign import itemsImpl :: forall f a. Cursor f (Array a) -> Accessor (Array (Cursor f a))

-- | An untracked copy of the current value. Not for an `AsyncStore`, which may
-- | not have one yet.
foreign import snapshot :: forall a. Store a -> Effect a

-- | A pure description of changes. Combine with `<>`; they apply in order, in
-- | one batch.
foreign import data Update :: Type -> Type

foreign import appendUpdate :: forall a. Update a -> Update a -> Update a
foreign import emptyUpdate :: forall a. Update a

instance Semigroup (Update a) where
  append = appendUpdate

instance Monoid (Update a) where
  mempty = emptyUpdate

-- | Applies an update. Readers see it after the next flush.
update :: forall m s. CanWrite m => StoreSetter s -> Update s -> m Unit
update setter change = write (runEffectFn2 updateImpl setter change)

foreign import updateImpl :: forall s. EffectFn2 (StoreSetter s) (Update s) Unit

at :: forall s a. Path s a -> Update a -> Update s
at (Path keys) change = atImpl keys change

foreign import atImpl :: forall s a. Array String -> Update a -> Update s

set :: forall a. StoreValue a => a -> Update a
set next = setImpl (preparer :: Preparer a) next

foreign import setImpl :: forall a. Preparer a -> a -> Update a

modify :: forall a. StoreValue a => (a -> a) -> Update a
modify f = modifyImpl (preparer :: Preparer a) f

foreign import modifyImpl :: forall a. Preparer a -> (a -> a) -> Update a

push :: forall a. StoreValue a => a -> Update (Array a)
push element = pushImpl (preparer :: Preparer a) element

foreign import pushImpl :: forall a. Preparer a -> a -> Update (Array a)

-- | Removes failing elements in place; kept elements keep their identity and
-- | readers.
foreign import filter :: forall a. (a -> Boolean) -> Update (Array a)

-- | Does nothing if the index is out of range.
foreign import atIndex :: forall a. Int -> Update a -> Update (Array a)

foreign import each :: forall a. Update a -> Update (Array a)

foreign import eachWhere :: forall a. (a -> Boolean) -> Update a -> Update (Array a)

-- | A keyed store has no general-purpose setter. Apply patches to the checked
-- | collection with Solid.KeyedArray.update before reconciling.
newtype KeyedSetter (field :: Symbol) (k :: Type) a = KeyedSetter (StoreSetter (Array a))

type role KeyedSetter nominal nominal nominal

createKeyedStore :: forall m field k a. MonadReactive m => StoreValue a => KeyedArray field k a -> m (Store (Array a) /\ KeyedSetter field k a)
createKeyedStore (KeyedArray _ rows) = do
  store /\ setter <- createStore (map _.value rows)
  pure (store /\ KeyedSetter setter)

reconcileBy :: forall m field a k. CanWrite m => StoreValue a => KeyedSetter field k a -> KeyedArray field k a -> m Unit
reconcileBy (KeyedSetter setter) (KeyedArray project rows) =
  update setter (reconcileByImpl (preparer :: Preparer (Array a)) project rows)

-- | `reconcile` for an array store or projection, matching elements by their
-- | validated `KeyedArray` key.
reconcileKeyed :: forall field k a. StoreValue a => KeyedArray field k a -> Update (Array a)
reconcileKeyed (KeyedArray project rows) =
  reconcileByImpl (preparer :: Preparer (Array a)) project rows

-- | `reconcile` for an array, matching elements by position.
reconcileByPosition :: forall a. StoreValue a => Array a -> Update (Array a)
reconcileByPosition next = reconcileByPositionImpl (preparer :: Preparer (Array a)) next

foreign import reconcileByPositionImpl :: forall a. Preparer (Array a) -> Array a -> Update (Array a)
foreign import reconcileByImpl :: forall a k. Preparer (Array a) -> (a -> k) -> Array (Entry k a) -> Update (Array a)

-- | A read-only store derived from reactive sources: `compute` is tracked and
-- | yields the update to apply whenever its dependencies change.
createProjection
  :: forall s
   . StoreObject s
  => StoreValue s
  => Accessor (Update s)
  -> s
  -> Setup (Store s)
createProjection compute seed =
  Setup (runEffectFn3 createProjectionImpl (preparer :: Preparer s) compute seed)

foreign import createProjectionImpl
  :: forall s
   . EffectFn3 (Preparer s) (Accessor (Update s)) s (Store s)

-- | Like `createProjection`, but the update comes from async work: readers
-- | suspend (show `loading` fallbacks) until the first update, and a change of
-- | `compute`'s dependencies kills the running `Aff`. `Refresh` re-runs it.
createProjectionAsync
  :: forall s
   . StoreObject s
  => StoreValue s
  => Accessor (Load (Update s))
  -> s
  -> Setup (AsyncStore s /\ Refresh s)
createProjectionAsync compute seed = Setup do
  parts <- runEffectFn4 createProjectionAsyncImpl affPromise (preparer :: Preparer s) compute seed
  pure (parts.store /\ parts.refresh)

foreign import createProjectionAsyncImpl
  :: forall s
   . EffectFn4
       AffPromise
       (Preparer s)
       (Accessor (Load (Update s)))
       s
       { store :: AsyncStore s, refresh :: Refresh s }

-- | A store derived like `createProjection` that can also be updated locally;
-- | a local update holds until `compute`'s dependencies change.
createDerivedStore
  :: forall s
   . StoreObject s
  => StoreValue s
  => Accessor (Update s)
  -> s
  -> Setup (Store s /\ StoreSetter s)
createDerivedStore compute seed = Setup do
  parts <- runEffectFn3 createDerivedStoreImpl (preparer :: Preparer s) compute seed
  pure (parts.store /\ parts.setter)

foreign import createDerivedStoreImpl
  :: forall s
   . EffectFn3 (Preparer s) (Accessor (Update s)) s { store :: Store s, setter :: StoreSetter s }

-- | `isSelected x` is true when `source` equals `x` (compared by `toKey`). A
-- | selection change notifies only the two affected readers. Keys are `Int`s
-- | or `String`s: `createSelector identity` for an `Int` id.
createSelector :: forall f a key. Tracked f => SelectorKey key => (a -> key) -> f a -> Setup (a -> f Boolean)
createSelector toKey source = Setup (map (fromAccessor <<< _) (runEffectFn2 createSelectorImpl toKey (toAccessor source)))

foreign import createSelectorImpl :: forall a key. EffectFn2 (a -> key) (Accessor a) (a -> Accessor Boolean)

-- | Values a selector indexes by as they are.
class SelectorKey :: Type -> Constraint
class SelectorKey key

instance SelectorKey Int
else instance SelectorKey String
else instance SelectorKey (Id entity)
else instance Fail (Text "Selector keys must be Int, String or Id") => SelectorKey key

-- | Updated only from a `Solid.Action.Action`; its updates show immediately
-- | and revert when the action settles.
foreign import data OptimisticStore :: Type -> Type

-- | A store whose updates are tentative: made during an action, reverted
-- | when it settles.
createOptimisticStore
  :: forall m s
   . MonadReactive m
  => StoreObject s
  => StoreValue s
  => s
  -> m (Store s /\ OptimisticStore s)
createOptimisticStore initial = liftReactive do
  parts <- runEffectFn2 createOptimisticStoreImpl (preparer :: Preparer s) initial
  pure (parts.store /\ parts.setter)

foreign import createOptimisticStoreImpl
  :: forall s
   . EffectFn2 (Preparer s) s { store :: Store s, setter :: OptimisticStore s }

-- | Follows `compute` like `createProjection`, with tentative updates layered
-- | on top during actions.
createOptimisticProjection
  :: forall s
   . StoreObject s
  => StoreValue s
  => Accessor (Update s)
  -> s
  -> Setup (Store s /\ OptimisticStore s)
createOptimisticProjection compute seed = Setup do
  parts <- runEffectFn3 createOptimisticProjectionImpl (preparer :: Preparer s) compute seed
  pure (parts.store /\ parts.setter)

foreign import createOptimisticProjectionImpl
  :: forall s
   . EffectFn3 (Preparer s) (Accessor (Update s)) s { store :: Store s, setter :: OptimisticStore s }

-- | Like `createProjectionAsync`, with tentative updates layered on top during
-- | actions. Readers suspend until the first update; `refresh` re-runs the load.
createOptimisticProjectionAsync
  :: forall s
   . StoreObject s
  => StoreValue s
  => Accessor (Load (Update s))
  -> s
  -> Setup { store :: AsyncStore s, setter :: OptimisticStore s, refresh :: Refresh s }
createOptimisticProjectionAsync compute seed =
  Setup (runEffectFn4 createOptimisticProjectionAsyncImpl affPromise (preparer :: Preparer s) compute seed)

foreign import createOptimisticProjectionAsyncImpl
  :: forall s
   . EffectFn4
       AffPromise
       (Preparer s)
       (Accessor (Load (Update s)))
       s
       { store :: AsyncStore s, setter :: OptimisticStore s, refresh :: Refresh s }

-- | A tentative update, as a step of a `Solid.Action.Action`.
updateOptimistic :: forall m s. MonadOptimistic m => OptimisticStore s -> Update s -> m Unit
updateOptimistic setter change = liftOptimistic (runEffectFn2 updateOptimisticImpl setter change)

foreign import updateOptimisticImpl :: forall s. EffectFn2 (OptimisticStore s) (Update s) Unit

-- | Marks the focused part of a store as pending until the action settles.
affects :: forall m f s. MonadOptimistic m => Tracked f => StoreObject s => Cursor f s -> m Unit
affects store = liftOptimistic (runEffectFn1 affectsImpl store)

foreign import affectsImpl :: forall f s. EffectFn1 (Cursor f s) Unit
