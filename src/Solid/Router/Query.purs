-- | Start a cached query while Solid is tracking the arguments. Use
-- | queryServer for a stable identity across SSR and hydration.
module Solid.Router.Query
  ( Query
  , query
  , queryServer
  , createQuery
  , createQueryWith
  , prefetch
  , QueryKey
  , queryKey
  , queryKeyFor
  , revalidate
  , revalidateWith
  , revalidateKeys
  , revalidateAll
  , module Exports
  ) where

import Prelude

import Control.Promise (Promise, fromAff, toAffE)
import Data.Function.Uncurried (Fn2, runFn2)
import Data.Tuple.Nested (type (/\))
import Effect (Effect)
import Effect.Uncurried (EffectFn2, runEffectFn2)
import Prim.Row as Row
import Solid.Async (AsyncOptions, class AsyncResult, Refresh, createAsyncWith)
import Solid.Internal.Scope (Load(..))
import Solid.Internal.Serializable (class Serializable)
import Solid.Internal.Serializable (class Serializable) as Exports
import Solid.Internal.ServerFunction (ServerFunction, checked)
import Solid.Setup (Setup)
import Solid.Signal (Accessor, Async)

foreign import data Query :: Type -> Type -> Type

-- | A client-local cache. Each allocation has its own namespace.
query :: forall a b. Serializable a => Serializable b => String -> (a -> Load b) -> Effect (Query a b)
query name load = runEffectFn2 queryImpl name (\a -> case load a of Load run -> fromAff run)

-- | Named by the server function; the client calls it with a `GET`.
queryServer :: forall a b. Serializable a => Serializable b => ServerFunction a b -> Query a b
queryServer fn = queryServerImpl (checked fn)

createQuery :: forall a b. Query a b -> Accessor a -> Setup (Async b /\ Refresh b)
createQuery = createQueryWith {}

createQueryWith
  :: forall a b given missing f
   . Row.Union given missing (AsyncOptions b)
  => AsyncResult given f
  => { | given }
  -> Query a b
  -> Accessor a
  -> Setup (f b /\ Refresh b)
createQueryWith options q args =
  createAsyncWith options (args <#> \arg -> Load (toAffE (runEffectFn2 runQueryImpl q arg)))

-- | Starts loading a value into the cache, e.g. from a route's `preload`.
prefetch :: forall a b. Query a b -> a -> Effect Unit
prefetch = runEffectFn2 prefetchImpl

-- | Names cached values: all of a query's, or one argument's. Also what a
-- | `Solid.Start.Response.Reply` revalidates.
newtype QueryKey = QueryKey String

derive newtype instance Eq QueryKey

foreign import queryKey :: forall a b. Query a b -> QueryKey

queryKeyFor :: forall a b. Query a b -> a -> QueryKey
queryKeyFor = runFn2 queryKeyForImpl

-- | Marks every cached value of a query stale and reloads the ones on screen.
revalidate :: forall a b. Query a b -> Effect Unit
revalidate q = revalidateKeys [ queryKey q ]

-- | Marks one argument's cached value stale and reloads it if it's on screen.
revalidateWith :: forall a b. Query a b -> a -> Effect Unit
revalidateWith q argument = revalidateKeys [ queryKeyFor q argument ]

foreign import revalidateKeys :: Array QueryKey -> Effect Unit

-- | Marks every cached query value stale, and reloads the ones on screen.
foreign import revalidateAll :: Effect Unit

foreign import queryImpl :: forall a b. EffectFn2 String (a -> Effect (Promise b)) (Query a b)
foreign import queryServerImpl :: forall a b. ServerFunction a b -> Query a b
foreign import runQueryImpl :: forall a b. EffectFn2 (Query a b) a (Promise b)
foreign import prefetchImpl :: forall a b. EffectFn2 (Query a b) a Unit
foreign import queryKeyForImpl :: forall a b. Fn2 (Query a b) a QueryKey
