-- | Stores: nested reactive state. Records and arrays are tracked per field and
-- | element. Any other type is replaced as a whole.
-- |
-- | ```purescript
-- | update setState $ at @"todos" (push todo)
-- | ```
module Solid.Store
  ( Store
  , AsyncStore
  , StoreSetter
  , class Cursor
  , createStore
  , createOptimisticStore
  , createProjection
  , createAsyncStore
  , focus
  , value
  , items
  , snapshot
  , Update
  , update
  , at
  , set
  , modify
  , push
  , filter
  , eachWhere
  , reconcile
  , createSelector
  , class SelectorKey
  ) where

import Prelude

import Control.Promise (Promise)
import Data.Symbol (class IsSymbol, reflectSymbol)
import Data.Tuple.Nested (type (/\), (/\))
import Effect (Effect)
import Effect.Aff (Aff)
import Effect.Class (class MonadEffect, liftEffect)
import Effect.Uncurried (EffectFn1, EffectFn2, runEffectFn1, runEffectFn2)
import Prim.Row as Row
import Solid.Async (ownedPromise)
import Solid.Internal.Setup (class MonadReactive, Setup(..), liftReactive)
import Solid.Internal.Tracked (class Tracked, Accessor, Async, fromAccessor)
import Solid.Signal (get)
import Type.Proxy (Proxy(..))

-- | A read-only view of a store, or of the part `focus` selects.
foreign import data Store :: Type -> Type

-- | A store that may not have loaded yet: show it with
-- | `Solid.Control.awaitStore`.
foreign import data AsyncStore :: Type -> Type

foreign import data StoreSetter :: Type -> Type

-- | Reading an `AsyncStore` gives `Async` values.
class Cursor :: (Type -> Type) -> (Type -> Type) -> Constraint
class Tracked f <= Cursor store f | store -> f

instance Cursor Store Accessor
instance Cursor AsyncStore Async

type Parts store s = { store :: store s, setter :: StoreSetter s, refresh :: Effect Unit }

createStore :: forall m r. MonadReactive m => Record r -> m (Store (Record r) /\ StoreSetter (Record r))
createStore initial = liftReactive (toPair <$> runEffectFn1 createStoreImpl initial)

-- | A store whose updates revert when the `Solid.Action` that made them settles.
createOptimisticStore :: forall m r. MonadReactive m => Record r -> m (Store (Record r) /\ StoreSetter (Record r))
createOptimisticStore initial = liftReactive (toPair <$> runEffectFn1 createOptimisticStoreImpl initial)

toPair :: forall s. Parts Store s -> Store s /\ StoreSetter s
toPair parts = parts.store /\ parts.setter

-- | A store that follows `source`. Only the fields that changed notify; array
-- | elements are matched by their `id`.
createProjection :: forall r. Accessor (Record r) -> Setup (Store (Record r))
createProjection = Setup <<< runEffectFn1 createProjectionImpl

-- | An optimistic store loaded by async work, and reloaded when what
-- | `compute` reads changes.
createAsyncStore
  :: forall r
   . Accessor (Aff (Record r))
  -> Setup { store :: AsyncStore (Record r), setter :: StoreSetter (Record r), refresh :: Effect Unit }
createAsyncStore compute = Setup (runEffectFn1 createAsyncStoreImpl (get compute >>= ownedPromise))

foreign import createStoreImpl :: forall s. EffectFn1 s (Parts Store s)
foreign import createOptimisticStoreImpl :: forall s. EffectFn1 s (Parts Store s)
foreign import createProjectionImpl :: forall s. EffectFn1 (Accessor s) (Store s)
foreign import createAsyncStoreImpl :: forall s. EffectFn1 (Effect (Promise s)) (Parts AsyncStore s)

-- | `focus @"todos" store`.
focus
  :: forall @label store f a rest r
   . Cursor store f
  => IsSymbol label
  => Row.Cons label a rest r
  => store (Record r)
  -> store a
focus = focusImpl (reflectSymbol (Proxy @label))

foreign import focusImpl :: forall store s a. String -> store s -> store a

-- | Tracks everything in the focused part.
value :: forall store f a. Cursor store f => store a -> f a
value = fromAccessor <<< valueImpl

foreign import valueImpl :: forall store a. store a -> Accessor a

-- | A store per element, for `Solid.Control.forEach`.
items :: forall store f r. Cursor store f => store (Array (Record r)) -> f (Array (store (Record r)))
items = fromAccessor <<< itemsImpl

foreign import itemsImpl :: forall store a. store (Array a) -> Accessor (Array (store a))

-- | An untracked copy of the current value.
foreign import snapshot :: forall a. Store a -> Effect a

-- | A change to a store. Combine several with `<>`.
foreign import data Update :: Type -> Type

foreign import appendUpdate :: forall a. Update a -> Update a -> Update a

instance Semigroup (Update a) where
  append = appendUpdate

update :: forall m s. MonadEffect m => StoreSetter s -> Update s -> m Unit
update setter = liftEffect <<< runEffectFn2 updateImpl setter

foreign import updateImpl :: forall s. EffectFn2 (StoreSetter s) (Update s) Unit

-- | `at @"todos" change` applies `change` to a field.
at :: forall @label a rest r. IsSymbol label => Row.Cons label a rest r => Update a -> Update (Record r)
at = atImpl (reflectSymbol (Proxy @label))

foreign import atImpl :: forall s a. String -> Update a -> Update s

set :: forall a. a -> Update a
set = modify <<< const

foreign import modify :: forall a. (a -> a) -> Update a

foreign import push :: forall a. a -> Update (Array a)

-- | Keeps the elements that pass, and their rows.
foreign import filter :: forall a. (a -> Boolean) -> Update (Array a)

foreign import eachWhere :: forall a. (a -> Boolean) -> Update a -> Update (Array a)

-- | `reconcile @"id" todos` replaces an array but keeps the elements whose
-- | `id` is still there, updating only their changed fields.
reconcile :: forall @key a rest r. IsSymbol key => Row.Cons key a rest r => Array (Record r) -> Update (Array (Record r))
reconcile = reconcileImpl (reflectSymbol (Proxy @key))

foreign import reconcileImpl :: forall a. String -> Array a -> Update (Array a)

-- | `isSelected key` is true while `source` is `key`. A change notifies only
-- | the two keys involved.
createSelector :: forall key. SelectorKey key => Accessor key -> Setup (key -> Accessor Boolean)
createSelector = Setup <<< runEffectFn1 createSelectorImpl

foreign import createSelectorImpl :: forall key. EffectFn1 (Accessor key) (key -> Accessor Boolean)

class SelectorKey :: Type -> Constraint
class SelectorKey key

instance SelectorKey Int
instance SelectorKey String
