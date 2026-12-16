-- | Opaque revisions and entities decoded at a data boundary.
-- | Use `Read.snapshot` in a query and `Mutation.edit original patch` in an editor.
module Solid.Revision (module Exports) where

import Solid.Internal.Revision (Revision, Snapshot, number, revision, identityOf, value) as Exports
