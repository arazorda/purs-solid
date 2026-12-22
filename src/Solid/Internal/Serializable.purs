-- | Internal.
module Solid.Internal.Serializable
  ( class Serializable
  , class EncodeFields
  , class DecodeFields
  , Sender
  , Browser
  , Server
  , encode
  , decode
  , encodeFields
  , decodeFields
  , decodeEffect
  , Reply
  ) where

import Prelude

import Data.Argonaut.Core (Json, caseJsonArray, caseJsonObject, fromArray, fromObject, isNull, jsonNull)
import Data.Argonaut.Decode (class DecodeJson, JsonDecodeError(..), decodeJson, printJsonDecodeError)
import Data.Argonaut.Encode (class EncodeJson, encodeJson)
import Data.Bifunctor (lmap)
import Data.Either (Either(..), either)
import Data.Maybe (Maybe(..), fromMaybe, maybe)
import Data.Nullable (Nullable, toMaybe)
import Data.Symbol (class IsSymbol, reflectSymbol)
import Data.TraversableWithIndex (traverseWithIndex)
import Effect (Effect)
import Effect.Exception (throw)
import Foreign.Object (Object)
import Foreign.Object as Object
import Prim.Row as Row
import Prim.RowList (class RowToList, Cons, Nil, RowList)
import Prim.TypeError (class Fail, Text)
import Record as Record
import Solid.Internal.Props (TrustedHtml(..))
import Type.Proxy (Proxy(..))
import Unsafe.Coerce (unsafeCoerce)
import Web.XHR.FormData (FormData)

-- | Who sends a value over the network.
data Sender

foreign import data Browser :: Sender
foreign import data Server :: Sender

-- | Values that `sender` can send: anything with argonaut codecs, and records,
-- | arrays and `Maybe`s of those. A browser can also send a submitted form, and
-- | the server a `Reply` or `TrustedHtml`. Anyone can pose as a browser, so HTML
-- | from there isn't trusted.
class Serializable :: Sender -> Type -> Constraint
class Serializable sender a where
  encode :: a -> Json
  decode :: Json -> Either JsonDecodeError a

instance Serializable Browser FormData where
  encode = unsafeCoerce
  decode = maybe (Left (TypeMismatch "FormData")) Right <<< toMaybe <<< toFormData
else instance Serializable Server (Reply a) where
  encode = unsafeCoerce
  decode = Right <<< unsafeCoerce
else instance Serializable Server TrustedHtml where
  encode (TrustedHtml html) = encodeJson html
  decode = map TrustedHtml <<< decodeJson
else instance Fail (Text "The browser can't send TrustedHtml, because anyone can pose as a browser. Send a String and sanitize it on the server.") => Serializable Browser TrustedHtml where
  encode = unsafeCoerce
  decode = unsafeCoerce
else instance Fail (Text "Can't send a Maybe inside a Maybe: Just Nothing would arrive as Nothing.") => Serializable sender (Maybe (Maybe a)) where
  encode = unsafeCoerce
  decode = unsafeCoerce
else instance Serializable sender a => Serializable sender (Maybe a) where
  encode = maybe jsonNull (encode @sender)
  decode json = if isNull json then Right Nothing else Just <$> decode @sender json
else instance Serializable sender a => Serializable sender (Array a) where
  encode = fromArray <<< map (encode @sender)
  decode = caseJsonArray (Left (TypeMismatch "Array")) (traverseWithIndex \index -> lmap (AtIndex index) <<< decode @sender)
else instance
  ( RowToList row list
  , EncodeFields sender list row
  , DecodeFields sender list row
  ) =>
  Serializable sender (Record row) where
  encode = fromObject <<< encodeFields @sender @list
  decode = caseJsonObject (Left (TypeMismatch "Object")) (decodeFields @sender @list)
else instance (EncodeJson a, DecodeJson a) => Serializable sender a where
  encode = encodeJson
  decode = decodeJson

class EncodeFields :: Sender -> RowList Type -> Row Type -> Constraint
class EncodeFields sender list row where
  encodeFields :: { | row } -> Object Json

instance EncodeFields sender Nil row where
  encodeFields _ = Object.empty

instance
  ( IsSymbol label
  , Row.Cons label a others row
  , Serializable sender a
  , EncodeFields sender rest row
  ) =>
  EncodeFields sender (Cons label a rest) row where
  encodeFields record = Object.insert (reflectSymbol label) (encode @sender (Record.get label record)) (encodeFields @sender @rest record)
    where
    label = Proxy @label

class DecodeFields :: Sender -> RowList Type -> Row Type -> Constraint
class DecodeFields sender list row | list -> row where
  decodeFields :: Object Json -> Either JsonDecodeError { | row }

instance DecodeFields sender Nil () where
  decodeFields _ = Right {}

instance
  ( IsSymbol label
  , Row.Cons label a others row
  , Row.Lacks label others
  , Serializable sender a
  , DecodeFields sender rest others
  ) =>
  DecodeFields sender (Cons label a rest) row where
  decodeFields object = Record.insert label
    <$> lmap (AtKey name) (decode @sender (fromMaybe jsonNull (Object.lookup name object)))
    <*> decodeFields @sender @rest object
    where
    label = Proxy @label
    name = reflectSymbol label

foreign import toFormData :: Json -> Nullable FormData

decodeEffect :: forall @sender a. Serializable sender a => Json -> Effect a
decodeEffect = either (throw <<< printJsonDecodeError) pure <<< decode @sender

-- | An encoded `a`, or a redirect or reload.
foreign import data Reply :: Type -> Type

type role Reply nominal
