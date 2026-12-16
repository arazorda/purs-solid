-- | Read-only query capabilities. Keep database-specific adapters in an audited module.
module Solid.Start.Read (module Exports, getText, parallel, fail, delay, local, snapshot) where

import Prelude
import Control.Parallel (parTraverse)
import Data.Either (either)
import Data.Maybe (Maybe)
import Data.String as String
import Data.Symbol (class IsSymbol)
import Effect.Aff (Milliseconds, error, throwError)
import Effect.Aff as Aff
import Effect.Class (liftEffect)
import Fetch (fetch)
import Prim.Row as Row
import Solid.Codec (Codec)
import Solid.Internal.Id (Id)
import Solid.Internal.Revision (Snapshot(..), validate)
import Solid.Internal.ServerFunction (Read(..), runRead)
import Solid.Internal.ServerFunction (Read) as Exports
import Solid.Start.RequestEvent (RequestEvent, Registry, readLocal)

-- | Import an entity and its persisted version together in a read adapter.
snapshot :: forall entity a. Id entity -> Int -> a -> Read (Snapshot entity a)
snapshot id version value = do
  revision <- either fail pure (validate version)
  pure (Snapshot { id, revision, value })

getText :: String -> Read String
getText url = Read do
  unless (String.startsWith (String.Pattern "https://") url || String.startsWith (String.Pattern "http://") url)
    (throwError (error "GET requires an HTTP(S) URL"))
  response <- fetch url {}
  unless response.ok do
    void response.text
    throwError (error ("GET failed with status " <> show response.status))
  response.text

parallel :: forall a b. (a -> Read b) -> Array a -> Read (Array b)
parallel f = Read <<< parTraverse (runRead <<< f)

fail :: forall a. String -> Read a
fail = Read <<< throwError <<< error

delay :: Milliseconds -> Read Unit
delay = Read <<< Aff.delay

local :: forall @name namespace schema rest a. IsSymbol name => Row.Cons name (Codec a) rest schema => Row.Lacks name rest => Registry namespace schema -> RequestEvent -> Read (Maybe a)
local registry = Read <<< liftEffect <<< readLocal @name registry
