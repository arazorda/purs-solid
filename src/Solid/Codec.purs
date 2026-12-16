-- | One schema for both sides of an SSR boundary. Compose codecs using
-- | records, arrays, optional fields, newtypes and tagged sums.
module Solid.Codec
  ( module Exports
  , encode
  , decode
  , string
  , boolean
  , int
  , array
  , maybe
  , either
  , wrapped
  , record
  , decodeKeyedArray
  , generic
  , sum
  , constructor
  , nullary
  , class Fields
  , fields
  ) where

import Prelude

import Data.Argonaut.Core (Json)
import Data.Argonaut.Core as Json
import Data.Bifunctor (lmap)
import Data.Either (Either(..), note)
import Data.Generic.Rep (class Generic, Argument(..), Constructor(..), NoArguments(..), Sum(..), from, to)
import Data.Int as Int
import Data.Maybe (Maybe(..))
import Data.Newtype (class Newtype, wrap, unwrap)
import Data.Symbol (class IsSymbol, reflectSymbol)
import Data.TraversableWithIndex (traverseWithIndex)
import Foreign.Object (Object)
import Foreign.Object as Object
import Prim.Row as Row
import Prim.RowList as RL
import Record as Record
import Solid.Internal.Codec (Codec(..))
import Solid.Internal.Codec (Codec) as Exports
import Solid.KeyedArray (class StableIdentity, KeyedArray, fromArray)
import Type.Proxy (Proxy(..))

encode :: forall a. Codec a -> a -> Json
encode (Codec codec) = codec.encode

decode :: forall a. Codec a -> Json -> Either String a
decode (Codec codec) = codec.decode

string :: Codec String
string = Codec { encode: Json.fromString, decode: note "expected string" <<< Json.toString }

boolean :: Codec Boolean
boolean = Codec { encode: Json.fromBoolean, decode: note "expected boolean" <<< Json.toBoolean }

int :: Codec Int
int = Codec
  { encode: Json.fromNumber <<< Int.toNumber
  , decode: \value -> note "expected 32-bit integer" (Json.toNumber value >>= Int.fromNumber)
  }

array :: forall a. Codec a -> Codec (Array a)
array item = Codec
  { encode: Json.fromArray <<< map (encode item)
  , decode: \value -> do
      values <- note "expected array" (Json.toArray value)
      traverseWithIndex (\i -> lmap (("[" <> show i <> "] ") <> _) <<< decode item) values
  }

-- | Zero or one elements, so nested optional values stay distinct.
maybe :: forall a. Codec a -> Codec (Maybe a)
maybe item = Codec
  { encode: case _ of
      Nothing -> Json.fromArray []
      Just value -> Json.fromArray [ encode item value ]
  , decode: \value -> case Json.toArray value of
      Just [] -> Right Nothing
      Just [ x ] -> Just <$> decode item x
      _ -> Left "expected zero or one elements"
  }

either :: forall a b. Codec a -> Codec b -> Codec (Either a b)
either left right = generic (sum (constructor left) (constructor right))

wrapped :: forall a b. Newtype a b => Codec b -> Codec a
wrapped codec = Codec { encode: encode codec <<< unwrap, decode: map wrap <<< decode codec }

-- | Project after decoding. The projection is not recoverable from JSON,
-- | so this is a one-way validation step rather than a Codec (KeyedArray k a).
decodeKeyedArray :: forall @field k row rest. IsSymbol field => Row.Cons field k rest row => Row.Lacks field rest => StableIdentity k => Codec (Record row) -> Json -> Either String (KeyedArray field k (Record row))
decodeKeyedArray item json =
  decode (array item) json >>= lmap (const "duplicate key") <<< fromArray @field

record :: forall schema list row. RL.RowToList schema list => Fields list schema row => Record schema -> Codec (Record row)
record schema = Codec
  { encode: Json.fromObject <<< codec.encode
  , decode: \json -> note "expected object" (Json.toObject json) >>= codec.decode
  }
  where
  codec = fields (Proxy :: Proxy list) schema

class Fields (list :: RL.RowList Type) (schema :: Row Type) (row :: Row Type) | list -> schema row where
  fields
    :: Proxy list
    -> Record schema
    -> { encode :: Record row -> Object Json, decode :: Object Json -> Either String (Record row) }

instance Fields RL.Nil () () where
  fields _ _ = { encode: const Object.empty, decode: const (Right {}) }

instance
  ( IsSymbol name
  , Row.Lacks "__proto__" schema
  , Row.Cons name (Codec a) tail schema
  , Row.Lacks name tail
  , Row.Cons name a rest row
  , Row.Lacks name rest
  , Fields xs tail rest
  ) =>
  Fields (RL.Cons name (Codec a) xs) schema row where
  fields _ schema =
    { encode: \value -> Object.insert name (encode item (Record.get label value)) (others.encode (Record.delete label value))
    , decode: \obj -> do
        raw <- note ("missing field " <> name) (Object.lookup name obj)
        value <- lmap ((name <> ": ") <> _) (decode item raw)
        Record.insert label value <$> others.decode obj
    }
    where
    label = Proxy :: Proxy name
    name = reflectSymbol label
    item = Record.get label schema
    others = fields (Proxy :: Proxy xs) (Record.delete label schema)

-- | The Generic representation checks that every constructor is covered.
generic :: forall a rep. Generic a rep => Codec rep -> Codec a
generic codec = Codec { encode: encode codec <<< from, decode: map to <<< decode codec }

sum :: forall a b. Codec a -> Codec b -> Codec (Sum a b)
sum left right = Codec
  { encode: case _ of
      Inl a -> Json.fromArray [ Json.fromBoolean false, encode left a ]
      Inr b -> Json.fromArray [ Json.fromBoolean true, encode right b ]
  , decode: \json -> case Json.toArray json of
      Just [ tag, value ] -> decode boolean tag >>= if _ then Inr <$> decode right value else Inl <$> decode left value
      _ -> Left "expected tagged sum"
  }

constructor :: forall @name a. Codec a -> Codec (Constructor name (Argument a))
constructor codec = Codec
  { encode: \(Constructor (Argument value)) -> encode codec value
  , decode: map (Constructor <<< Argument) <<< decode codec
  }

nullary :: forall @name. Codec (Constructor name NoArguments)
nullary = Codec
  { encode: const Json.jsonNull
  , decode: \value -> if Json.isNull value then Right (Constructor NoArguments) else Left "expected null"
  }
