-- | Owned setup allocates reactive state and registers work.
module Solid.Setup (module Exports, newRef, shared, onServer) where

import Prelude

import Effect.Ref (Ref)
import Effect.Ref as Ref
import Solid.Internal.Setup (ServerDecl(..), Setup, SetupFor(..))
import Solid.Internal.Setup (Setup, SetupFor, ServerDecl, class ServerResponse, class MonadReactive) as Exports
import Solid.Web (isServer)

-- | Universal setup is valid in either specialized environment.
shared :: forall env a. Setup a -> SetupFor env a
shared (Setup work) = Setup work

-- | Server response declarations may accompany a universal view. Only
-- | non-allocating `ServerDecl` operations are accepted, so server-only code
-- | cannot allocate reactive primitives or shift hydration IDs.
onServer :: ServerDecl Unit -> Setup Unit
onServer (ServerDecl work) = Setup (isServer >>= flip when work)

newRef :: forall a. a -> Setup (Ref a)
newRef = Setup <<< Ref.new
