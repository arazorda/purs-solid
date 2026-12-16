module Solid.Internal.Revision where

import Prelude

import Data.Either (Either(..))
import Prim.Row as Row
import Solid.Internal.Codec (Codec(..))
import Solid.Internal.Id (Id)
import Solid.Internal.Schema as Codec
import Solid.Internal.Serializable (class Serializable)

-- | A nonnegative version specific to one entity or collection type.
newtype Revision (domain :: Type) = Revision Int

type role Revision nominal

derive newtype instance Eq (Revision domain)
derive newtype instance Ord (Revision domain)
derive newtype instance Show (Revision domain)

number :: forall domain. Revision domain -> Int
number (Revision n) = n

validate :: forall domain. Int -> Either String (Revision domain)
validate n = if n < 0 then Left "expected a nonnegative revision" else Right (Revision n)

instance Serializable (Revision domain) where
  wire = case Codec.refined Codec.int validate number of Codec c -> c

-- | The ID, revision and value captured when the editor opened.
newtype Snapshot entity a = Snapshot { id :: Id entity, revision :: Revision entity, value :: a }

type role Snapshot nominal nominal

derive newtype instance Serializable a => Serializable (Snapshot entity a)

value :: forall entity a. Snapshot entity a -> a
value (Snapshot row) = row.value

identityOf :: forall entity a. Snapshot entity a -> Id entity
identityOf (Snapshot row) = row.id

revision :: forall entity a. Snapshot entity a -> Revision entity
revision (Snapshot row) = row.revision

newtype Change entity a = Change { id :: Id entity, expectedRevision :: Revision entity, change :: a }

type role Change nominal nominal

derive newtype instance Serializable a => Serializable (Change entity a)

-- | An editor can change fields of the value, never the identity or version.
edit
  :: forall entity row patch rest
   . Row.Union patch rest row
  => Row.Lacks "id" patch
  => Row.Lacks "revision" patch
  => Row.Lacks "expectedRevision" patch
  => Snapshot entity (Record row)
  -> Record patch
  -> Change entity (Record patch)
edit (Snapshot row) change = Change { id: row.id, expectedRevision: row.revision, change }
