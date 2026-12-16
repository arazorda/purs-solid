-- | Opaque revisions and entities decoded at a data boundary.
-- | Use `Read.snapshot` in a query and `Mutation.edit original patch` in an editor.
module Solid.Revision (module Exports, fromInt) where

import Data.Either (Either)
import Solid.Internal.Revision (Revision, Snapshot, number, revision, identityOf, value) as Exports
import Solid.Internal.Revision (Revision, validate)

-- | Construct a validated nonnegative revision for a domain or collection.
fromInt :: forall @domain. Int -> Either String (Revision domain)
fromInt = validate
