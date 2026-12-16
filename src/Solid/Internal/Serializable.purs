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
import Data.Maybe (Maybe, maybe)
import Data.Nullable as Nullable
import Data.Nullable (Nullable)
import Data.Symbol (class IsSymbol)
import Data.Traversable (traverse)
import Effect (Effect)
import Effect.Aff (Aff, error, throwError)
import Foreign.Object (Object)
import Prim.Row as Row
import Prim.RowList (class RowToList, RowList)
import Prim.RowList as RL
import Prim.TypeError (class Fail, Above, Beside, Quote, Text)
import Record as Record
import Solid.Codec as C
import Solid.Internal.Codec (Codec(..))
import Type.Proxy (Proxy(..))

-- | The dictionary carries both directions. A structural representation
-- | allows deriving through a newtype without making Codec coercible.
type Wire a = { encode :: a -> Json, decode :: Json -> Either String a }

class Serializable a where
  wire :: Wire a

codec :: forall a. Serializable a => Codec a
codec = Codec wire

decodeAff :: forall a. Serializable a => Json -> Aff a
decodeAff = either (throwError <<< error <<< ("Invalid wire value: " <> _)) pure <<< wire.decode

unpack :: forall a. Codec a -> Wire a
unpack (Codec value) = value

instance Serializable String where
  wire = unpack C.string

instance Serializable Int where
  wire = unpack C.int

instance Serializable Number where
  wire = { encode: Json.fromNumber, decode: note "expected number" <<< Json.toNumber }

instance Serializable Boolean where
  wire = unpack C.boolean

instance Serializable Unit where
  wire = { encode: const Json.jsonNull, decode: \j -> if Json.isNull j then Right unit else Left "expected null" }

instance Serializable Json where
  wire = { encode: identity, decode: Right }

instance Serializable a => Serializable (Nullable a) where
  wire =
    { encode: maybe Json.jsonNull (C.encode codec) <<< Nullable.toMaybe
    , decode: \j -> if Json.isNull j then Right Nullable.null else Nullable.notNull <$> C.decode codec j
    }

instance Serializable a => Serializable (Array a) where
  wire = unpack (C.array codec)

instance Serializable a => Serializable (Object a) where
  wire =
    { encode: Json.fromObject <<< map (C.encode codec)
    , decode: \j -> note "expected object" (Json.toObject j) >>= traverse (C.decode codec)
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

instance
  Fail
    ( Above (Beside (Text "Can't send ") (Beside (Quote (Maybe a)) (Text " between server and client as-is.")))
        (Text "Use `Nullable` (PureScript ADTs lose their constructors when serialized).")
    ) =>
  Serializable (Maybe a) where
  wire = invalid

instance
  Fail
    ( Above (Beside (Text "Can't send ") (Beside (Quote (Either a b)) (Text " between server and client as-is.")))
        (Text "Use a record of `Nullable` fields, or an explicit JSON codec.")
    ) =>
  Serializable (Either a b) where
  wire = invalid

instance Fail (Text "Functions can't be sent between server and client.") => Serializable (a -> b) where
  wire = invalid

instance Fail (Text "Effects can't be sent between server and client.") => Serializable (Effect a) where
  wire = invalid

invalid :: forall a. Wire a
invalid = { encode: const Json.jsonNull, decode: const (Left "Unsupported wire type") }
