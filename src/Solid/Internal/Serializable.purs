module Solid.Internal.Serializable
  ( class Serializable
  , class Lossless
  , class LosslessFields
  , encode
  , decode
  , decodeEffect
  , Reply
  ) where

import Prelude

import Data.Argonaut.Core (Json)
import Data.Argonaut.Decode (class DecodeJson, JsonDecodeError(..), decodeJson, printJsonDecodeError)
import Data.Argonaut.Encode (class EncodeJson, encodeJson)
import Data.Either (Either(..), either)
import Data.Maybe (Maybe, maybe)
import Data.Nullable (Nullable, toMaybe)
import Effect (Effect)
import Effect.Exception (throw)
import Prim.RowList (class RowToList, Cons, Nil, RowList)
import Prim.TypeError (class Fail, Text)
import Unsafe.Coerce (unsafeCoerce)
import Web.XHR.FormData (FormData)

-- | Values that can cross the network: anything with argonaut codecs, a
-- | submitted form, and a `Reply`.
class Serializable a where
  encode :: a -> Json
  decode :: Json -> Either JsonDecodeError a

instance Serializable FormData where
  encode = unsafeCoerce
  decode = maybe (Left (TypeMismatch "FormData")) Right <<< toMaybe <<< toFormData
else instance Serializable (Reply a) where
  encode = unsafeCoerce
  decode = Right <<< unsafeCoerce
else instance (Lossless a, EncodeJson a, DecodeJson a) => Serializable a where
  encode = encodeJson
  decode = decodeJson

-- | Rejects a `Maybe` directly inside a `Maybe`, also in records and arrays:
-- | argonaut encodes `Just Nothing` and `Nothing` the same way.
class Lossless :: Type -> Constraint
class Lossless a

instance Fail (Text "Can't send a Maybe inside a Maybe: Just Nothing would arrive as Nothing.") => Lossless (Maybe (Maybe a))
else instance Lossless a => Lossless (Maybe a)
else instance Lossless a => Lossless (Array a)
else instance (RowToList row list, LosslessFields list) => Lossless (Record row)
else instance Lossless a

class LosslessFields :: RowList Type -> Constraint
class LosslessFields list

instance LosslessFields Nil
instance (Lossless a, LosslessFields rest) => LosslessFields (Cons label a rest)

foreign import toFormData :: Json -> Nullable FormData

decodeEffect :: forall a. Serializable a => Json -> Effect a
decodeEffect = either (throw <<< printJsonDecodeError) pure <<< decode

-- | An encoded `a`, or a redirect or reload.
foreign import data Reply :: Type -> Type

type role Reply nominal
