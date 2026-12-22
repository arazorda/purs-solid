-- | Cached queries. Revalidating one reloads it wherever it's shown.
module Solid.Router.Query
  ( module Exports
  , Query
  , query
  , queryServer
  , useQuery
  , prefetch
  , QueryKey
  , queryKey
  , revalidate
  ) where

import Prelude

import Control.Promise (Promise, fromAff, toAffE)
import Data.Argonaut.Core (Json)
import Data.Function.Uncurried (Fn2, runFn2)
import Data.Tuple.Nested (type (/\))
import Effect (Effect)
import Effect.Aff (Aff)
import Effect.Class (liftEffect)
import Effect.Uncurried (EffectFn1, EffectFn2, runEffectFn1, runEffectFn2)
import Solid.Async (AsyncSsr, createAsyncWith, onClient, serialized)
import Solid.Internal.Serializable (class Serializable, Browser, Server, decodeEffect, encode)
import Solid.Internal.Serializable (class Serializable) as Exports
import Solid.Setup (Setup)
import Solid.Signal (Accessor, Async)
import Solid.Start.ServerFunction (Read, ServerFunction)
import Unsafe.Coerce (unsafeCoerce)

-- | Arguments are encoded because the cache compares them as JSON.
data Query a b = Query RawQuery (a -> Json) (Json -> Effect b) (AsyncSsr b)

type role Query nominal nominal

foreign import data RawQuery :: Type

-- | Define it at the top level, with a name of its own.
query :: forall a b. Serializable Browser a => String -> (a -> Aff b) -> Query a b
query name load = Query raw (encode @Browser) (pure <<< unsafeCoerce) onClient
  where
  raw = runFn2 queryImpl name \argument -> fromAff (liftEffect (decodeEffect @Browser argument) >>= load)

-- | Loads on the server and sends the value with the page. The browser calls
-- | the function with a `GET`.
queryServer :: forall a b. Serializable Browser a => Serializable Server b => ServerFunction Read a b -> Query a b
queryServer fn = Query (queryServerImpl fn) (encode @Browser) (decodeEffect @Server) serialized

-- | The effect reloads it.
useQuery :: forall a b. Query a b -> Accessor a -> Setup (Async b /\ Effect Unit)
useQuery (Query raw toJson fromJson ssr) argument = createAsyncWith { ssr } $ argument <#> \a ->
  toAffE (runEffectFn2 runQueryImpl raw (toJson a)) >>= liftEffect <<< fromJson

-- | Starts loading a value, e.g. in a route's `preload`.
prefetch :: forall a b. Query a b -> a -> Effect Unit
prefetch (Query raw toJson _ _) = void <<< runEffectFn2 runQueryImpl raw <<< toJson

newtype QueryKey = QueryKey String

queryKey :: forall a b. Query a b -> QueryKey
queryKey (Query raw _ _ _) = queryKeyImpl raw

-- | Reloads the queries that are shown and drops the rest from the cache.
revalidate :: Array QueryKey -> Effect Unit
revalidate = runEffectFn1 revalidateImpl

foreign import queryImpl :: forall a. Fn2 String (Json -> Effect (Promise a)) RawQuery
foreign import queryServerImpl :: forall a b. ServerFunction Read a b -> RawQuery
foreign import runQueryImpl :: EffectFn2 RawQuery Json (Promise Json)
foreign import queryKeyImpl :: RawQuery -> QueryKey
foreign import revalidateImpl :: EffectFn1 (Array QueryKey) Unit
