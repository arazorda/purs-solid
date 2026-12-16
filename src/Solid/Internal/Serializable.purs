-- | Internal: not part of the public API.
module Solid.Internal.Serializable
  ( class Serializable
  , Wire
  , wire
  , schema
  , codec
  , decodeAff
  , class SerializableFields
  ) where

import Prelude

import Data.Argonaut.Core (Json)
import Data.Argonaut.Core as Json
import Data.Either (Either(..), either, note)
import Data.Maybe (Maybe)
import Data.Nullable (Nullable)
import Data.Symbol (class IsSymbol)
import Data.TraversableWithIndex (traverseWithIndex)
import Effect (Effect)
import Effect.Aff (Aff, error, throwError)
import Foreign.Object (Object)
import Prim.Row as Row
import Prim.RowList (class RowToList, RowList)
import Prim.RowList as RL
import Prim.TypeError (class Fail, Text)
import Record as Record
import Solid.Internal.Id (Id, entityId, idValue)
import Solid.Internal.Schema as C
import Solid.Internal.Codec (Codec(..), DecodeError, describe, problem, at, Segment(..))
import Data.Bifunctor (lmap)
import Type.Proxy (Proxy(..))

-- | The dictionary carries both directions. A structural representation
-- | allows deriving through a newtype without making Codec coercible.
type Wire a = { encode :: a -> Json, decode :: Json -> Either DecodeError a }

class Serializable a where
  wire :: Wire a

codec :: forall a. Serializable a => Codec a
codec = Codec wire

decodeAff :: forall a. Serializable a => Json -> Aff a
decodeAff = either (throwError <<< error <<< ("Invalid wire value: " <> _) <<< describe) pure <<< wire.decode

unpack :: forall a. Codec a -> Wire a
unpack (Codec value) = value

instance Serializable (Id entity) where
  wire = unpack (C.refined C.int entityId idValue)

instance Serializable String where
  wire = unpack C.string

instance Serializable Int where
  wire = unpack C.int

instance Fail (Text "Use FiniteNumber for JSON numbers") => Serializable Number where
  wire = invalid

instance Serializable Boolean where
  wire = unpack C.boolean

instance Serializable Unit where
  wire = { encode: const Json.jsonNull, decode: \j -> if Json.isNull j then Right unit else Left (problem "expected null") }

instance Fail (Text "Decode raw JSON with an explicit schema first") => Serializable Json where
  wire = invalid

instance Fail (Text "Use Maybe for lossless optional values") => Serializable (Nullable a) where
  wire = invalid

instance Serializable a => Serializable (Maybe a) where
  wire = unpack (C.maybe codec)

instance (Serializable a, Serializable b) => Serializable (Either a b) where
  wire = unpack (C.either codec codec)

instance Serializable a => Serializable (Array a) where
  wire = unpack (C.array codec)

instance Serializable a => Serializable (Object a) where
  wire =
    { encode: Json.fromObject <<< map (C.encode codec)
    , decode: \j -> note (problem "expected object") (Json.toObject j) >>= traverseWithIndex (\k -> lmap (at (Field k)) <<< C.decodeDetailed codec)
    }

instance (RowToList row list, SerializableFields list fields, RowToList fields codecs, C.Fields codecs fields row) => Serializable (Record row) where
  wire = unpack (C.record (schema (Proxy :: Proxy list)))

class SerializableFields (list :: RowList Type) (fields :: Row Type) | list -> fields where
  schema :: Proxy list -> Record fields

instance SerializableFields RL.Nil () where
  schema _ = {}

instance
  ( IsSymbol name
  , Serializable a
  , SerializableFields tail rest
  , Row.Cons name (Codec a) rest fields
  , Row.Lacks name rest
  ) =>
  SerializableFields (RL.Cons name a tail) fields where
  schema _ = Record.insert (Proxy :: Proxy name) (codec :: Codec a) (schema (Proxy :: Proxy tail))

instance Fail (Text "Functions can't be sent between server and client.") => Serializable (a -> b) where
  wire = invalid

instance Fail (Text "Effects can't be sent between server and client.") => Serializable (Effect a) where
  wire = invalid

invalid :: forall a. Wire a
invalid = { encode: const Json.jsonNull, decode: const (Left (problem "Unsupported wire type")) }
