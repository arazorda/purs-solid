-- | One schema for both sides of an SSR boundary. Compose codecs using
-- | records, arrays, optional fields, newtypes and tagged sums.
module Solid.Internal.Schema
  ( module Exports
  , encode
  , decode
  , decodeDetailed
  , refined
  , string
  , boolean
  , int
  , array
  , maybe
  , either
  , wrapped
  , record
  , decodeKeyedArray
  , versioned
  , migrate
  , class DifferentVersions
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
import Prim.TypeError (class Fail, Text)
import Record as Record
import Solid.Internal.Codec (Codec(..), DecodeError, Segment(..), at, describe, problem)
import Solid.Internal.Codec (Codec, DecodeError, Segment(..)) as Exports
import Solid.KeyedArray (class StableIdentity, KeyedArray, fromArray)
import Type.Proxy (Proxy(..))

encode :: forall a. Codec a -> a -> Json
encode (Codec codec) = codec.encode

decode :: forall a. Codec a -> Json -> Either String a
decode codec = lmap describe <<< decodeDetailed codec

decodeDetailed :: forall a. Codec a -> Json -> Either DecodeError a
decodeDetailed (Codec codec) = codec.decode

refined :: forall a b. Codec a -> (a -> Either String b) -> (b -> a) -> Codec b
refined codec check unwrapValue = Codec
  { encode: encode codec <<< unwrapValue
  , decode: \raw -> decodeDetailed codec raw >>= lmap problem <<< check
  }

string :: Codec String
string = Codec { encode: Json.fromString, decode: note (problem "expected string") <<< Json.toString }

boolean :: Codec Boolean
boolean = Codec { encode: Json.fromBoolean, decode: note (problem "expected boolean") <<< Json.toBoolean }

int :: Codec Int
int = Codec
  { encode: Json.fromNumber <<< Int.toNumber
  , decode: \value -> note (problem "expected 32-bit integer") (Json.toNumber value >>= Int.fromNumber)
  }

array :: forall a. Codec a -> Codec (Array a)
array item = Codec
  { encode: Json.fromArray <<< map (encode item)
  , decode: \value -> do
      values <- note (problem "expected array") (Json.toArray value)
      traverseWithIndex (\i -> lmap (at (Index i)) <<< decodeDetailed item) values
  }

-- | Zero or one elements, so nested optional values stay distinct.
maybe :: forall a. Codec a -> Codec (Maybe a)
maybe item = Codec
  { encode: case _ of
      Nothing -> Json.fromArray []
      Just value -> Json.fromArray [ encode item value ]
  , decode: \value -> case Json.toArray value of
      Just [] -> Right Nothing
      Just [ x ] -> Just <$> lmap (at (Index 0)) (decodeDetailed item x)
      _ -> Left (problem "expected zero or one elements")
  }

either :: forall a b. Codec a -> Codec b -> Codec (Either a b)
either left right = generic (sum (constructor left) (constructor right))

wrapped :: forall a b. Newtype a b => Codec b -> Codec a
wrapped codec = Codec { encode: encode codec <<< unwrap, decode: map wrap <<< decodeDetailed codec }

-- | Decode each row before checking the declared identity field for duplicates.
decodeKeyedArray :: forall @field k row rest. IsSymbol field => Row.Cons field k rest row => Row.Lacks field rest => StableIdentity k => Codec (Record row) -> Json -> Either String (KeyedArray field k (Record row))
decodeKeyedArray item json =
  decode (array item) json >>= lmap (const "duplicate key") <<< fromArray @field

record :: forall schema list row. RL.RowToList schema list => Fields list schema row => Record schema -> Codec (Record row)
record schema = Codec
  { encode: Json.fromObject <<< codec.encode
  , decode: \json -> note (problem "expected object") (Json.toObject json) >>= codec.decode
  }
  where
  codec = fields (Proxy :: Proxy list) schema

class Fields (list :: RL.RowList Type) (schema :: Row Type) (row :: Row Type) | list -> schema row where
  fields
    :: Proxy list
    -> Record schema
    -> { encode :: Record row -> Object Json, decode :: Object Json -> Either DecodeError (Record row) }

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
        raw <- note (at (Field name) (problem "missing field")) (Object.lookup name obj)
        value <- lmap (at (Field name)) (decodeDetailed item raw)
        Record.insert label value <$> others.decode obj
    }
    where
    label = Proxy :: Proxy name
    name = reflectSymbol label
    item = Record.get label schema
    others = fields (Proxy :: Proxy xs) (Record.delete label schema)

-- | The Generic representation checks that every constructor is covered.
generic :: forall a rep. Generic a rep => Codec rep -> Codec a
generic codec = Codec { encode: encode codec <<< from, decode: map to <<< decodeDetailed codec }

-- | A named envelope stays stable when a Generic sum is reordered.
tagged :: String -> String -> Json -> Json
tagged field tag value = Json.fromObject
  (Object.insert field (Json.fromString tag) (Object.singleton "value" value))

payload :: String -> Json -> Either DecodeError { tag :: String, value :: Json }
payload field json = do
  obj <- note (problem "expected tagged object") (Json.toObject json)
  tag <- note (at (Field field) (problem ("expected string " <> field))) (Object.lookup field obj >>= Json.toString)
  value <- note (at (Field "value") (problem "missing value")) (Object.lookup "value" obj)
  pure { tag, value }

versioned :: forall @version a. IsSymbol version => Codec a -> Codec a
versioned item = Codec
  { encode: tagged "version" version <<< encode item
  , decode: \json -> do
      envelope <- payload "version" json
      if envelope.tag == version then lmap (at (Field "value")) (decodeDetailed item envelope.value)
      else Left (problem ("unsupported version " <> envelope.tag))
  }
  where
  version = reflectSymbol (Proxy :: Proxy version)

class DifferentVersions (old :: Symbol) (current :: Symbol)

instance Fail (Text "Migration requires distinct versions") => DifferentVersions same same
else instance DifferentVersions old current

-- | Write only the current format. A malformed current payload must never
-- | fall back to an older, potentially more permissive decoder.
migrate :: forall @old @current a b. IsSymbol old => IsSymbol current => DifferentVersions old current => Codec a -> (a -> Either String b) -> Codec b -> Codec b
migrate previous upgrade next = Codec
  { encode: encode current
  , decode: \json -> do
      envelope <- payload "version" json
      if envelope.tag == reflectSymbol (Proxy :: Proxy old) then lmap (at (Field "value")) (decodeDetailed previous envelope.value >>= lmap problem <<< upgrade)
      else decodeDetailed current json
  }
  where
  current = versioned @current next

sum :: forall a b. Codec a -> Codec b -> Codec (Sum a b)
sum left right = Codec
  { encode: case _ of
      Inl a -> encode left a
      Inr b -> encode right b
  , decode: \json -> case decodeDetailed left json of
      Right a -> Right (Inl a)
      Left err -> lmap (combine err) (Inr <$> decodeDetailed right json)
  }
  where
  -- A matching constructor reached its payload. Preserve that path even
  -- when another branch reports a mismatch at the tag.
  combine a b
    | a.path /= [] = a
    | b.path /= [] = b
    | otherwise = problem (describe a <> " or " <> describe b)

named :: forall a. String -> Codec a -> Codec a
named name item = Codec
  { encode: tagged "tag" name <<< encode item
  , decode: \json -> do
      envelope <- payload "tag" json
      if envelope.tag == name then lmap (at (Field "value")) (decodeDetailed item envelope.value)
      else Left (problem ("expected constructor " <> name))
  }

constructor :: forall @name a. IsSymbol name => Codec a -> Codec (Constructor name (Argument a))
constructor codec = named (reflectSymbol (Proxy :: Proxy name)) $ Codec
  { encode: \(Constructor (Argument value)) -> encode codec value
  , decode: map (Constructor <<< Argument) <<< decodeDetailed codec
  }

nullary :: forall @name. IsSymbol name => Codec (Constructor name NoArguments)
nullary = named (reflectSymbol (Proxy :: Proxy name)) $ Codec
  { encode: const Json.jsonNull
  , decode: \value -> if Json.isNull value then Right (Constructor NoArguments) else Left (problem "expected null")
  }
