module Solid.Internal.Serializable
  ( class Serializable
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
import Data.Maybe (maybe)
import Data.Nullable (Nullable, toMaybe)
import Effect (Effect)
import Effect.Exception (throw)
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
else instance (EncodeJson a, DecodeJson a) => Serializable a where
  encode = encodeJson
  decode = decodeJson

foreign import toFormData :: Json -> Nullable FormData

decodeEffect :: forall a. Serializable a => Json -> Effect a
decodeEffect = either (throw <<< printJsonDecodeError) pure <<< decode

-- | An encoded `a`, or a redirect or reload.
foreign import data Reply :: Type -> Type

type role Reply nominal
