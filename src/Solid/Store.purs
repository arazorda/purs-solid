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
  , ProjectionOptions
  , AsyncStoreOptions
  , createStore
  , createOptimisticStore
  , createProjection
  , createProjectionWith
  , createAsyncStore
  , createAsyncStoreWith
  , focus
  , value
  , items
  , snapshot
  , Update
  , update
  , at
  , atIndex
  , set
  , modify
  , push
  , unshift
  , insertAt
  , removeAt
  , swap
  , filter
  , each
  , eachWhere
  , reconcile
  , reconcileRecord
  , createSelector
  , createSelectorBy
  , class SelectorKey
  , selectorKey
  ) where

import Prelude

import Control.Promise (Promise)
import Data.Argonaut.Core (Json)
import Data.Symbol (class IsSymbol, reflectSymbol)
import Data.Tuple.Nested (type (/\), (/\))
import Effect (Effect)
import Effect.Aff (Aff)
import Effect.Class (class MonadEffect, liftEffect)
import Effect.Uncurried (EffectFn1, EffectFn2, runEffectFn1, runEffectFn2)
import Prim.Row as Row
import Solid.Async (AsyncSsr, onClient, ownedPromise)
import Solid.Internal.Setup (class MonadReactive, Setup(..), liftReactive)
import Solid.Internal.Tracked (class Tracked, Accessor, Async, fromAccessor)
import Solid.Signal (get)
import Type.Proxy (Proxy(..))

-- | A read-only view of a store, or of the part `focus` selects.
foreign import data Store :: Type -> Type

-- | A store that may not have loaded yet: show it with
-- | `Solid.Control.awaitStore` or `Solid.Control.suspendStore`.
foreign import data AsyncStore :: Type -> Type

foreign import data StoreSetter :: Type -> Type

-- | Reading an `AsyncStore` gives `Async` values.
class Cursor :: (Type -> Type) -> (Type -> Type) -> Constraint
class Tracked f <= Cursor store f | store -> f

instance Cursor Store Accessor
instance Cursor AsyncStore Async

type Parts store s = { store :: store s, setter :: StoreSetter s, refresh :: Effect Unit }

type ProjectionOptions =
  ( name :: String
  , key :: String
  )

type AsyncStoreOptions r =
  ( name :: String
  , key :: String
  -- | Where a server-rendered page loads the store. `onClient` by default.
  , ssr :: AsyncSsr (Record r)
  -- | Hold back the streamed page until the store is ready.
  , deferStream :: Boolean
  )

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
createProjection = createProjectionWith {}

-- | Takes any subset of `ProjectionOptions`.
createProjectionWith
  :: forall r given missing
   . Row.Union given missing ProjectionOptions
  => { | given }
  -> Accessor (Record r)
  -> Setup (Store (Record r))
createProjectionWith options source = Setup (runEffectFn2 createProjectionImpl options source)

-- | An optimistic store loaded by async work, and reloaded when what
-- | `compute` reads changes.
createAsyncStore
  :: forall r
   . Accessor (Aff (Record r))
  -> Setup { store :: AsyncStore (Record r), setter :: StoreSetter (Record r), refresh :: Effect Unit }
createAsyncStore = createAsyncStoreWith {}

-- | Takes any subset of `AsyncStoreOptions`.
createAsyncStoreWith
  :: forall r given missing
   . Row.Union given missing (AsyncStoreOptions r)
  => { | given }
  -> Accessor (Aff (Record r))
  -> Setup { store :: AsyncStore (Record r), setter :: StoreSetter (Record r), refresh :: Effect Unit }
createAsyncStoreWith options compute = Setup do
  runEffectFn2 createAsyncStoreImpl { onClient, options } \toJson ->
    get compute >>= ownedPromise <<< map toJson

foreign import createStoreImpl :: forall s. EffectFn1 s (Parts Store s)
foreign import createOptimisticStoreImpl :: forall s. EffectFn1 s (Parts Store s)
foreign import createProjectionImpl :: forall options s. EffectFn2 { | options } (Accessor s) (Store s)
foreign import createAsyncStoreImpl
  :: forall options s
   . EffectFn2
       { onClient :: AsyncSsr s, options :: { | options } }
       ((s -> Json) -> Effect (Promise Json))
       (Parts AsyncStore s)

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
foreign import memptyUpdate :: forall a. Update a

instance Semigroup (Update a) where
  append = appendUpdate

instance Monoid (Update a) where
  mempty = memptyUpdate

update :: forall m s. MonadEffect m => StoreSetter s -> Update s -> m Unit
update setter = liftEffect <<< runEffectFn2 updateImpl setter

foreign import updateImpl :: forall s. EffectFn2 (StoreSetter s) (Update s) Unit

-- | `at @"todos" change` applies `change` to a field.
at :: forall @label a rest r. IsSymbol label => Row.Cons label a rest r => Update a -> Update (Record r)
at = atImpl (reflectSymbol (Proxy @label))

foreign import atImpl :: forall s a. String -> Update a -> Update s

-- | Applies `change` to the element at `index`, if in bounds.
foreign import atIndex :: forall a. Int -> Update a -> Update (Array a)

set :: forall a. a -> Update a
set = modify <<< const

foreign import modify :: forall a. (a -> a) -> Update a

foreign import push :: forall a. a -> Update (Array a)

foreign import unshift :: forall a. a -> Update (Array a)

foreign import insertAt :: forall a. Int -> a -> Update (Array a)

foreign import removeAt :: forall a. Int -> Update (Array a)

foreign import swap :: forall a. Int -> Int -> Update (Array a)

-- | Keeps the elements that pass, and their rows.
foreign import filter :: forall a. (a -> Boolean) -> Update (Array a)

-- | Applies `change` to every element of the array.
foreign import each :: forall a. Update a -> Update (Array a)

foreign import eachWhere :: forall a. (a -> Boolean) -> Update a -> Update (Array a)

-- | `reconcile @"id" todos` replaces an array but keeps the elements whose
-- | `id` is still there, updating only their changed fields.
reconcile :: forall @key a rest r. IsSymbol key => Row.Cons key a rest r => Array (Record r) -> Update (Array (Record r))
reconcile = reconcileImpl (reflectSymbol (Proxy @key))

foreign import reconcileImpl :: forall a. String -> Array a -> Update (Array a)

-- | Replaces a record in place, updating only the fields that changed (even if
-- | an `id` field changes). Nested arrays inside the record reconcile by position.
foreign import reconcileRecord :: forall r. Record r -> Update (Record r)

-- | `isSelected key` is true while `source` is `key`. A change notifies only
-- | the two keys involved.
createSelector :: forall key. SelectorKey key => Accessor key -> Setup (key -> Accessor Boolean)
createSelector = createSelectorBy selectorKey

-- | Like `createSelector`, with a function that turns each key into a unique
-- | string.
createSelectorBy :: forall key. (key -> String) -> Accessor key -> Setup (key -> Accessor Boolean)
createSelectorBy toKey source = Setup (runEffectFn2 createSelectorImpl toKey source)

foreign import createSelectorImpl :: forall key. EffectFn2 (key -> String) (Accessor key) (key -> Accessor Boolean)

class SelectorKey :: Type -> Constraint
class SelectorKey key where
  selectorKey :: key -> String

instance SelectorKey Int where
  selectorKey = show

instance SelectorKey String where
  selectorKey = identity
