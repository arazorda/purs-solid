-- | Checked values for external data. There are no public constructors or
-- | Newtype instances, including for values decoded from a server.
module Solid.Refined
  ( FiniteNumber
  , finiteNumber
  , toNumber
  , finiteNumberCodec
  , PositiveInt
  , positiveInt
  , toInt
  , positiveIntCodec
  , NonEmptyString
  , nonEmptyString
  , toString
  , nonEmptyStringCodec
  , Email
  , email
  , emailAddress
  , emailCodec
  , SafeUrl
  , safeUrl
  , mailtoUrl
  , href
  , urlOrHash
  , safeUrlCodec
  , module Identity
  , idCodec
  , UserEntity
  , UserId
  , userId
  , userIdValue
  , userIdCodec
  ) where

import Prelude

import Data.Either (Either(..), note)
import Data.String as String
import Solid.Internal.Id (Id, entityId, idValue)
import Solid.Internal.Id (Id, entityId, idValue) as Identity
import Solid.Codec as C
import Solid.Internal.Codec (Codec(..), problem)
import Data.Argonaut.Core as Json
import Data.Bifunctor (lmap)
import Solid.Internal.Serializable (class Serializable)

newtype FiniteNumber = FiniteNumber Number

derive newtype instance Eq FiniteNumber
derive newtype instance Ord FiniteNumber
derive newtype instance Show FiniteNumber

foreign import finite :: Number -> Boolean

finiteNumber :: Number -> Either String FiniteNumber
finiteNumber n =
  if finite n then Right (FiniteNumber (if n == 0.0 then 0.0 else n))
  else Left "expected a finite number"

toNumber :: FiniteNumber -> Number
toNumber (FiniteNumber n) = n

finiteNumberCodec :: Codec FiniteNumber
finiteNumberCodec = Codec
  { encode: Json.fromNumber <<< toNumber
  , decode: \json -> lmap problem (note "expected number" (Json.toNumber json) >>= finiteNumber)
  }

instance Serializable FiniteNumber where
  wire = case finiteNumberCodec of Codec c -> c

newtype PositiveInt = PositiveInt Int

derive newtype instance Eq PositiveInt
derive newtype instance Ord PositiveInt
derive newtype instance Show PositiveInt

positiveInt :: Int -> Either String PositiveInt
positiveInt n = if n > 0 then Right (PositiveInt n) else Left "expected a positive integer"

toInt :: PositiveInt -> Int
toInt (PositiveInt n) = n

positiveIntCodec :: Codec PositiveInt
positiveIntCodec = C.refined C.int positiveInt toInt

instance Serializable PositiveInt where
  wire = case positiveIntCodec of Codec c -> c

newtype NonEmptyString = NonEmptyString String

derive newtype instance Eq NonEmptyString
derive newtype instance Ord NonEmptyString
derive newtype instance Show NonEmptyString

nonEmptyString :: String -> Either String NonEmptyString
nonEmptyString s = if String.null (String.trim s) then Left "expected non-blank text" else Right (NonEmptyString s)

toString :: NonEmptyString -> String
toString (NonEmptyString s) = s

nonEmptyStringCodec :: Codec NonEmptyString
nonEmptyStringCodec = C.refined C.string nonEmptyString toString

instance Serializable NonEmptyString where
  wire = case nonEmptyStringCodec of Codec c -> c

idCodec :: forall entity. Codec (Id entity)
idCodec = C.derived

data UserEntity
type UserId = Id UserEntity

userId :: Int -> Either String UserId
userId = entityId

userIdValue :: UserId -> Int
userIdValue = idValue

userIdCodec :: Codec UserId
userIdCodec = C.derived

newtype Email = Email String

derive newtype instance Eq Email
derive newtype instance Ord Email
derive newtype instance Show Email

-- | A conservative address syntax check. Deliverability requires verification.
email :: String -> Either String Email
email s = if validEmail s then Right (Email s) else Left "expected an email address"

emailAddress :: Email -> String
emailAddress (Email value) = value

emailCodec :: Codec Email
emailCodec = C.refined C.string email emailAddress

instance Serializable Email where
  wire = case emailCodec of Codec c -> c

newtype SafeUrl = SafeUrl String

derive newtype instance Eq SafeUrl
derive newtype instance Ord SafeUrl
derive newtype instance Show SafeUrl

-- | HTTP(S) or a relative link. This does not enforce a host allowlist.
safeUrl :: String -> Either String SafeUrl
safeUrl url = if validUrl url then Right (SafeUrl url) else Left "expected an HTTP(S) or relative link"

-- | Construct a mailto: link from a validated email address.
mailtoUrl :: Email -> SafeUrl
mailtoUrl addr = SafeUrl ("mailto:" <> emailAddress addr)

-- | Explicit fallback for navigation links. For resources, handle Left
-- | from safeUrl and omit the element on failure.
urlOrHash :: String -> SafeUrl
urlOrHash input = case safeUrl input of
  Left _ -> SafeUrl "#"
  Right url -> url

href :: SafeUrl -> String
href (SafeUrl url) = url

safeUrlCodec :: Codec SafeUrl
safeUrlCodec = C.refined C.string safeUrl href

instance Serializable SafeUrl where
  wire = case safeUrlCodec of Codec c -> c

foreign import validEmail :: String -> Boolean
foreign import validUrl :: String -> Boolean
