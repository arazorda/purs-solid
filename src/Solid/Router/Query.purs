-- | Start a cached query while Solid is tracking the arguments. Use
-- | queryServer for a stable identity across SSR and hydration.
module Solid.Router.Query
  ( Query
  , query
  , queryServer
  , createQuery
  , useQuery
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
import Data.Argonaut.Core (Json)
import Data.Function.Uncurried (Fn2, runFn2)
import Data.Tuple.Nested ((/\), type (/\))
import Effect (Effect)
import Effect.Uncurried (EffectFn2, runEffectFn2)
import Prim.Row as Row
import Solid.Async (AsyncOptions, class AsyncResult, Refresh, createAsyncWith, serialized)
import Solid.Internal.Scope (class CanWrite, Load(..), write)
import Solid.Internal.Serializable (class Serializable, decodeAff, wire)
import Solid.Internal.Serializable (class Serializable) as Exports
import Solid.Internal.ServerFunction (ServerQuery, checked)
import Solid.Internal.Setup (RouteSetup)
import Solid.Setup (shared)
import Solid.Signal (Accessor, Async)

foreign import data RawQuery :: Type
data Query a b = Query RawQuery (a -> Json) (Json -> Load b)

type role Query nominal nominal

-- | A client-local cache. Each allocation has its own namespace.
query :: forall a b. Serializable a => Serializable b => String -> (a -> Load b) -> Effect (Query a b)
query name load = do
  raw <- runEffectFn2 queryImpl name \input -> fromAff do
    a <- decodeAff input
    case load a of Load run -> wire.encode <$> run
  pure (Query raw wire.encode (Load <<< decodeAff))

-- | Named by the server function; the client calls it with a `GET`.
queryServer :: forall a b. Serializable a => Serializable b => ServerQuery a b -> Query a b
queryServer fn = Query (queryServerImpl (checked fn)) wire.encode (Load <<< decodeAff)

-- | A serialized query with a stable server identity. Inside `Router.page`,
-- | use `useQuery Api.getUser (_.id <$> params)` to track a route parameter.
useQuery :: forall a b. Serializable a => Serializable b => ServerQuery a b -> Accessor a -> RouteSetup { data :: Async b, refresh :: Refresh b }
useQuery fn args = do
  result /\ refresh <- createQueryWith { ssr: serialized } (queryServer fn) args
  pure { data: result, refresh }

createQuery :: forall a b. Query a b -> Accessor a -> RouteSetup (Async b /\ Refresh b)
createQuery = createQueryWith {}

createQueryWith
  :: forall a b given missing f
   . Row.Union given missing (AsyncOptions b)
  => AsyncResult given f
  => { | given }
  -> Query a b
  -> Accessor a
  -> RouteSetup (f b /\ Refresh b)
createQueryWith options (Query q encode decode) args =
  shared $ createAsyncWith options (args <#> \arg -> Load (toAffE (runEffectFn2 runQueryImpl q (encode arg))) >>= decode)

-- | Starts loading a value into the cache, e.g. from a route's `preload` or an event.
prefetch :: forall m a b. CanWrite m => Query a b -> a -> m Unit
prefetch (Query q encode _) = write <<< runEffectFn2 prefetchImpl q <<< encode

-- | Names cached values: all of a query's, or one argument's. Also what a
-- | `Solid.Start.Response.Reply` revalidates.
newtype QueryKey = QueryKey String

derive newtype instance Eq QueryKey

foreign import queryKeyImpl :: RawQuery -> QueryKey

queryKey :: forall a b. Query a b -> QueryKey
queryKey (Query q _ _) = queryKeyImpl q

queryKeyFor :: forall a b. Query a b -> a -> QueryKey
queryKeyFor (Query q encode _) = runFn2 queryKeyForImpl q <<< encode

-- | Marks every cached value of a query stale and reloads the ones on screen.
revalidate :: forall m a b. CanWrite m => Query a b -> m Unit
revalidate q = revalidateKeys [ queryKey q ]

-- | Marks one argument's cached value stale and reloads it if it's on screen.
revalidateWith :: forall m a b. CanWrite m => Query a b -> a -> m Unit
revalidateWith q argument = revalidateKeys [ queryKeyFor q argument ]

revalidateKeys :: forall m. CanWrite m => Array QueryKey -> m Unit
revalidateKeys = write <<< revalidateKeysImpl

-- | Marks every cached query value stale, and reloads the ones on screen.
revalidateAll :: forall m. CanWrite m => m Unit
revalidateAll = write revalidateAllImpl

foreign import revalidateKeysImpl :: Array QueryKey -> Effect Unit
foreign import revalidateAllImpl :: Effect Unit

foreign import queryImpl :: EffectFn2 String (Json -> Effect (Promise Json)) RawQuery
foreign import queryServerImpl :: forall a b. ServerQuery a b -> RawQuery
foreign import runQueryImpl :: EffectFn2 RawQuery Json (Promise Json)
foreign import prefetchImpl :: EffectFn2 RawQuery Json Unit
foreign import queryKeyForImpl :: Fn2 RawQuery Json QueryKey
