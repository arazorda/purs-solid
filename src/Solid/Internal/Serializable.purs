-- | Internal: not part of the public API.
module Solid.Internal.Serializable
  ( class Serializable
  , Wire
  , wire
  , codec
  , decodeAff
  , class SerializableFields
  , serializableFields
  , class SerializableRep
  , repCodec
  , derivedGeneric
  ) where

import Prelude

import Data.Argonaut.Core (Json)
import Data.Argonaut.Core as Json
import Data.Array as Array
import Data.Either (Either(..), either)
import Data.Generic.Rep (class Generic, Argument(..), Constructor(..), NoArguments(..), Product, Sum)
import Data.Maybe (Maybe)
import Data.Nullable (Nullable)
import Data.Symbol (class IsSymbol, reflectSymbol)
import Effect (Effect)
import Effect.Aff (Aff, error, throwError)
import Foreign.Object (Object)
import Prim.Row as Row
import Prim.RowList (class RowToList, RowList)
import Prim.RowList as RL
import Prim.TypeError (class Fail, Text)
import Solid.Internal.Codec (Codec(..), DecodeError, describe, problem)
import Solid.Internal.Id (Id, entityId, idValue)
import Solid.Internal.Schema as C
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
  wire = unpack C.unit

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
  wire = unpack (C.object codec)

instance (RowToList row list, Row.Lacks "__proto__" row, SerializableFields list) => Serializable (Record row) where
  wire = unpack (C.recordFromFields (serializableFields (Proxy :: Proxy list)))

instance Fail (Text "Functions can't be sent between server and client.") => Serializable (a -> b) where
  wire = invalid

instance Fail (Text "Effects can't be sent between server and client.") => Serializable (Effect a) where
  wire = invalid

class SerializableFields (list :: RowList Type) where
  serializableFields :: Proxy list -> Array C.FieldCodec

instance SerializableFields RL.Nil where
  serializableFields _ = []

instance (IsSymbol name, Serializable a, SerializableFields tail) => SerializableFields (RL.Cons name a tail) where
  serializableFields _ =
    Array.cons (C.fieldCodec (reflectSymbol (Proxy :: Proxy name)) (codec :: Codec a)) (serializableFields (Proxy :: Proxy tail))

-- | Automatically derive a named-constructor codec for any `Generic` ADT whose
-- | constructor payloads are `Serializable`.
derivedGeneric :: forall a rep. Generic a rep => SerializableRep rep => Codec a
derivedGeneric = C.generic repCodec

class SerializableRep rep where
  repCodec :: Codec rep

instance SerializableRep NoArguments where
  repCodec = C.imap (const NoArguments) (const unit) C.unit

else instance Serializable a => SerializableRep (Argument a) where
  repCodec = C.imap Argument (\(Argument a) -> a) codec

else instance (SerializableRep a, SerializableRep b) => SerializableRep (Product a b) where
  repCodec = C.product repCodec repCodec

else instance (SerializableRep a, SerializableRep b) => SerializableRep (Sum a b) where
  repCodec = C.sum repCodec repCodec

else instance IsSymbol name => SerializableRep (Constructor name NoArguments) where
  repCodec = C.nullary @name

else instance (IsSymbol name, Serializable a) => SerializableRep (Constructor name (Argument a)) where
  repCodec = C.constructor @name codec

else instance (IsSymbol name, SerializableRep args) => SerializableRep (Constructor name args) where
  repCodec = C.named (reflectSymbol (Proxy :: Proxy name)) (C.imap Constructor (\(Constructor x) -> x) repCodec)

invalid :: forall a. Wire a
invalid = { encode: const Json.jsonNull, decode: const (Left (problem "Unsupported wire type")) }
