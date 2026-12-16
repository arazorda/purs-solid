-- | Owned setup allocates reactive state and registers work.
module Solid.Setup (module Exports, newRef) where

import Prelude

import Effect.Ref (Ref)
import Effect.Ref as Ref
import Solid.Internal.Setup (Setup(..))
import Solid.Internal.Setup (Setup, class MonadReactive) as Exports

newRef :: forall a. a -> Setup (Ref a)
newRef = Setup <<< Ref.new
