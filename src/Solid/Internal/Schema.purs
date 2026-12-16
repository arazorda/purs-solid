-- | One schema for both sides of an SSR boundary. Compose codecs using
-- | records, arrays, optional fields, newtypes and tagged sums.
module Solid.Internal.Schema
  ( module Exports
  , encode
  , decode
  , decodeDetailed
  , imap
  , refined
  , unit
  , string
  , boolean
  , int
  , array
  , object
  , maybe
  , either
  , wrapped
  , record
  , FieldCodec
  , fieldCodec
  , recordFromFields
  , keyedArray
  , decodeKeyedArray
  , versioned
  , migrate
  , migrateFrom
  , class DifferentVersions
  , generic
  , sum
  , product
  , named
  , constructor
  , nullary
  , class Fields
  , fields
  ) where

import Prelude
import Data.Unit as Unit

import Data.Argonaut.Core (Json)
import Data.Argonaut.Core as Json
import Data.Array as Array
import Data.Bifunctor (lmap)
import Data.Either (Either(..), note)
import Data.Either as Either
import Data.Function.Uncurried (Fn2, Fn4, Fn6, Fn7, runFn2, runFn4, runFn6, runFn7)
import Data.Generic.Rep (class Generic, Argument(..), Constructor(..), NoArguments(..), Product(..), Sum(..), from, to)
import Data.Int as Int
import Data.Maybe (Maybe(..))
import Data.Newtype (class Newtype, wrap, unwrap)
import Data.Symbol (class IsSymbol, reflectSymbol)
import Foreign.Object (Object)
import Foreign.Object as Object
import Prim.Row as Row
import Prim.RowList as RL
import Prim.TypeError (class Fail, Text)
import Record.Unsafe (unsafeGet)
import Solid.Internal.Codec (Codec(..), DecodeError, Segment(..), at, describe, problem)
import Solid.Internal.Codec (Codec, DecodeError, Segment(..)) as Exports
import Solid.KeyedArray (class StableIdentity, KeyedArray, fromArray, toArray)
import Type.Proxy (Proxy(..))
import Unsafe.Coerce (unsafeCoerce)

encode :: forall a. Codec a -> a -> Json
encode (Codec codec) = codec.encode

decode :: forall a. Codec a -> Json -> Either String a
decode codec = lmap describe <<< decodeDetailed codec

decodeDetailed :: forall a. Codec a -> Json -> Either DecodeError a
decodeDetailed (Codec codec) = codec.decode

imap :: forall a b. (a -> b) -> (b -> a) -> Codec a -> Codec b
imap fromA toA codec = Codec
  { encode: encode codec <<< toA
  , decode: map fromA <<< decodeDetailed codec
  }

refined :: forall a b. Codec a -> (a -> Either String b) -> (b -> a) -> Codec b
refined codec check unwrapValue = Codec
  { encode: encode codec <<< unwrapValue
  , decode: \raw -> decodeDetailed codec raw >>= lmap problem <<< check
  }

unit :: Codec Unit
unit = Codec
  { encode: const Json.jsonNull
  , decode: \j -> if Json.isNull j then Right Unit.unit else Left (problem "expected null")
  }

string :: Codec String
string = Codec { encode: Json.fromString, decode: note (problem "expected string") <<< Json.toString }

boolean :: Codec Boolean
boolean = Codec { encode: Json.fromBoolean, decode: note (problem "expected boolean") <<< Json.toBoolean }

int :: Codec Int
int = Codec
  { encode: Json.fromNumber <<< Int.toNumber
  , decode: \value -> note (problem "expected 32-bit integer") (Json.toNumber value >>= Int.fromNumber <#> normalizeZero)
  }

array :: forall a. Codec a -> Codec (Array a)
array item = Codec
  { encode: Json.fromArray <<< map (encode item)
  , decode: \value -> do
      values <- note (problem "expected array") (Json.toArray value)
      runFn6 decodeArrayImpl Either.either Left Right (at <<< Index) (decodeDetailed item) values
  }

object :: forall a. Codec a -> Codec (Object a)
object item = Codec
  { encode: Json.fromObject <<< runFn2 encodeObjectImpl (encode item)
  , decode: \value -> do
      obj <- note (problem "expected object") (Json.toObject value)
      runFn7 decodeObjectImpl Either.either Left Right (at <<< Field) (problem "forbidden key __proto__") (decodeDetailed item) obj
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

-- | Composable codec for a validated keyed array.
keyedArray
  :: forall @field k row rest
   . IsSymbol field
  => Row.Cons field k rest row
  => Row.Lacks field rest
  => StableIdentity k
  => Codec (Record row)
  -> Codec (KeyedArray field k (Record row))
keyedArray item = refined (array item) (lmap (const "duplicate key") <<< fromArray @field) toArray

-- | Decode each row before checking the declared identity field for duplicates.
decodeKeyedArray
  :: forall @field k row rest
   . IsSymbol field
  => Row.Cons field k rest row
  => Row.Lacks field rest
  => StableIdentity k
  => Codec (Record row)
  -> Json
  -> Either String (KeyedArray field k (Record row))
decodeKeyedArray item = decode (keyedArray @field item)

foreign import data FieldCodec :: Type

fieldCodec :: forall a. String -> Codec a -> FieldCodec
fieldCodec name (Codec c) = unsafeCoerce { name, encode: c.encode, decode: c.decode }

recordFromFields :: forall row. Array FieldCodec -> Codec (Record row)
recordFromFields descriptors = Codec
  { encode: Json.fromObject <<< runFn2 encodeFieldsImpl descriptors
  , decode: \json -> do
      obj <- note (problem "expected object") (Json.toObject json)
      runFn7 decodeFieldsImpl Either.either Left Right (at <<< Field) (problem "missing field") descriptors obj
  }

record :: forall schema list row. RL.RowToList schema list => Fields list schema row => Record schema -> Codec (Record row)
record schema = recordFromFields (fields (Proxy :: Proxy list) schema)

class Fields (list :: RL.RowList Type) (schema :: Row Type) (row :: Row Type) | list -> schema row where
  fields :: Proxy list -> Record schema -> Array FieldCodec

instance Fields RL.Nil () () where
  fields _ _ = []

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
    Array.cons (fieldCodec name item) (fields (Proxy :: Proxy xs) (unsafeCoerce schema :: Record tail))
    where
    name = reflectSymbol (Proxy :: Proxy name)
    item = unsafeGet name schema :: Codec a

-- | The Generic representation checks that every constructor is covered.
generic :: forall a rep. Generic a rep => Codec rep -> Codec a
generic codec = Codec { encode: encode codec <<< from, decode: map to <<< decodeDetailed codec }

-- | A named envelope stays stable when a Generic sum is reordered.
tagged :: String -> String -> Json -> Json
tagged field tag value = Json.fromObject
  (Object.insert field (Json.fromString tag) (Object.singleton "value" value))

lookupOwn :: String -> Object Json -> Maybe Json
lookupOwn = runFn4 lookupOwnImpl Nothing Just

payload :: String -> Json -> Either DecodeError { tag :: String, value :: Json }
payload field json = do
  obj <- note (problem "expected tagged object") (Json.toObject json)
  tag <- note (at (Field field) (problem ("expected string " <> field))) (lookupOwn field obj >>= Json.toString)
  value <- note (at (Field "value") (problem "missing value")) (lookupOwn "value" obj)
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
  { encode: tagged "version" currentVersion <<< encode next
  , decode: \json -> do
      envelope <- payload "version" json
      if envelope.tag == oldVersion then lmap (at (Field "value")) (decodeDetailed previous envelope.value >>= lmap problem <<< upgrade)
      else if envelope.tag == currentVersion then lmap (at (Field "value")) (decodeDetailed next envelope.value)
      else Left (problem ("unsupported version " <> envelope.tag))
  }
  where
  oldVersion = reflectSymbol (Proxy :: Proxy old)
  currentVersion = reflectSymbol (Proxy :: Proxy current)

-- | Layer an additional legacy version onto an already versioned/migrated codec
-- | so v1 -> v2 -> v3 chains share a single outer version envelope.
migrateFrom :: forall @old a b. IsSymbol old => Codec a -> (a -> Either String b) -> Codec b -> Codec b
migrateFrom previous upgrade next = Codec
  { encode: encode next
  , decode: \json -> do
      envelope <- payload "version" json
      if envelope.tag == oldVersion then lmap (at (Field "value")) (decodeDetailed previous envelope.value >>= lmap problem <<< upgrade)
      else decodeDetailed next json
  }
  where
  oldVersion = reflectSymbol (Proxy :: Proxy old)

sum :: forall a b. Codec a -> Codec b -> Codec (Sum a b)
sum left right = Codec
  { encode: case _ of
      Inl a -> encode left a
      Inr b -> encode right b
  , decode: \json -> case decodeDetailed left json of
      Right a -> Right (Inl a)
      Left err
        | err.path /= [] -> Left err
        | otherwise -> lmap (combine err) (Inr <$> decodeDetailed right json)
  }
  where
  combine a b
    | b.path /= [] = b
    | otherwise = problem (describe a <> " or " <> describe b)

-- | Multi-argument Generic constructors, encoded as a fixed-length JSON array.
product :: forall a b. Codec a -> Codec b -> Codec (Product a b)
product left right = Codec
  { encode: \(Product a b) -> Json.fromArray [ encode left a, encode right b ]
  , decode: \json -> case Json.toArray json of
      Just [ x, y ] -> Product
        <$> lmap (at (Index 0)) (decodeDetailed left x)
        <*> lmap (at (Index 1)) (decodeDetailed right y)
      _ -> Left (problem "expected 2-element product array")
  }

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

foreign import normalizeZero :: Int -> Int
foreign import lookupOwnImpl :: forall a. Fn4 (Maybe a) (a -> Maybe a) String (Object a) (Maybe a)
foreign import encodeFieldsImpl :: forall r. Fn2 (Array FieldCodec) (Record r) (Object Json)
foreign import decodeFieldsImpl
  :: forall r
   . Fn7
       (forall a b c. (a -> c) -> (b -> c) -> Either a b -> c)
       (forall a b. a -> Either a b)
       (forall a b. b -> Either a b)
       (String -> DecodeError -> DecodeError)
       DecodeError
       (Array FieldCodec)
       (Object Json)
       (Either DecodeError (Record r))

foreign import decodeArrayImpl
  :: forall a
   . Fn6
       (forall x y z. (x -> z) -> (y -> z) -> Either x y -> z)
       (forall x y. x -> Either x y)
       (forall x y. y -> Either x y)
       (Int -> DecodeError -> DecodeError)
       (Json -> Either DecodeError a)
       (Array Json)
       (Either DecodeError (Array a))

foreign import encodeObjectImpl :: forall a. Fn2 (a -> Json) (Object a) (Object Json)
foreign import decodeObjectImpl
  :: forall a
   . Fn7
       (forall x y z. (x -> z) -> (y -> z) -> Either x y -> z)
       (forall x y. x -> Either x y)
       (forall x y. y -> Either x y)
       (String -> DecodeError -> DecodeError)
       DecodeError
       (Json -> Either DecodeError a)
       (Object Json)
       (Either DecodeError (Object a))
