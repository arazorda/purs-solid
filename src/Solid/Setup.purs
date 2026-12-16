-- | Owned setup allocates reactive state and registers work.
module Solid.Setup (module Exports, newRef, shared, onServer) where

import Prelude

import Effect.Ref (Ref)
import Effect.Ref as Ref
import Solid.Internal.Setup (Setup, SetupFor(..))
import Solid.Internal.Setup (Setup, SetupFor, class MonadReactive) as Exports

import Solid.Internal.View (Server)
import Solid.Web (isServer)

-- | Universal setup is valid in either specialized environment.
shared :: forall env a. Setup a -> SetupFor env a
shared (Setup work) = Setup work

-- | Server declarations may accompany a universal view. No server value
-- | can flow into that view and the browser never executes the declaration.
onServer :: SetupFor Server Unit -> Setup Unit
onServer (Setup work) = Setup (isServer >>= flip when work)

newRef :: forall a. a -> Setup (Ref a)
newRef = Setup <<< Ref.new
