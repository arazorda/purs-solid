-- | The current server request, available in middleware, server functions and
-- | during rendering. On the client there is none.
module Solid.Start.RequestEvent
  ( RequestEvent
  , getRequestEvent
  , request
  , cookies
  , cookie
  , CookieOptions
  , SameSite
  , lax
  , strict
  , none
  , setCookie
  , deleteCookie
  , setResponseStatus
  , setResponseHeader
  , appendResponseHeader
  , Registry
  , registry
  , readLocal
  , writeLocal
  , LocalKey
  , localKey
  , getLocal
  , setLocal
  ) where

import Prelude

import Data.Argonaut.Core (Json)
import Data.Either (either)
import Data.Maybe (Maybe(..))
import Data.Nullable (Nullable, toMaybe)
import Data.Symbol (class IsSymbol, reflectSymbol)
import Effect (Effect)
import Effect.Exception (throw)
import Effect.Uncurried (EffectFn1, runEffectFn1, EffectFn2, EffectFn3, EffectFn4, runEffectFn2, runEffectFn3, runEffectFn4)
import Foreign.Object (Object)
import Foreign.Object as Object
import Prim.Row as Row
import Prim.RowList as RL
import Record as Record
import Solid.Codec (Codec, class Fields, decode, encode)
import Type.Proxy (Proxy(..))
import Web.Fetch.Request (Request)

foreign import data RequestEvent :: Type

getRequestEvent :: Effect (Maybe RequestEvent)
getRequestEvent = toMaybe <$> getRequestEventImpl

foreign import getRequestEventImpl :: Effect (Nullable RequestEvent)

foreign import request :: RequestEvent -> Request

-- | URI-decoded.
foreign import cookies :: RequestEvent -> Object String

cookie :: String -> RequestEvent -> Maybe String
cookie name = Object.lookup name <<< cookies

newtype SameSite = SameSite String

derive newtype instance Eq SameSite

lax :: SameSite
lax = SameSite "lax"

strict :: SameSite
strict = SameSite "strict"

none :: SameSite
none = SameSite "none"

type CookieOptions =
  ( path :: String
  , domain :: String
  -- | Seconds.
  , maxAge :: Int
  , httpOnly :: Boolean
  , secure :: Boolean
  , sameSite :: SameSite
  , partitioned :: Boolean
  )

-- | Takes any subset of `CookieOptions`. Unset fields default to path `/`,
-- | `HttpOnly`, `Secure` and `SameSite=Lax`.
setCookie
  :: forall given missing
   . Row.Union given missing CookieOptions
  => String
  -> String
  -> { | given }
  -> RequestEvent
  -> Effect Unit
setCookie name value options event = runEffectFn4 setCookieImpl event name value options

foreign import setCookieImpl :: forall options. EffectFn4 RequestEvent String String { | options } Unit

-- | Expires the cookie. Pass the `path` and `domain` it was set with.
deleteCookie
  :: forall given missing
   . Row.Union given missing CookieOptions
  => String
  -> { | given }
  -> RequestEvent
  -> Effect Unit
deleteCookie name options event = runEffectFn3 deleteCookieImpl event name options

foreign import deleteCookieImpl :: forall options. EffectFn3 RequestEvent String { | options } Unit

-- | For middleware and server functions; while rendering, use
-- | `Solid.Start.Response.httpStatus`.
setResponseStatus :: Int -> RequestEvent -> Effect Unit
setResponseStatus status event = runEffectFn2 setResponseStatusImpl event status

foreign import setResponseStatusImpl :: EffectFn2 RequestEvent Int Unit

setResponseHeader :: String -> String -> RequestEvent -> Effect Unit
setResponseHeader name value event = runEffectFn4 responseHeaderImpl event name value false

appendResponseHeader :: String -> String -> RequestEvent -> Effect Unit
appendResponseHeader name value event = runEffectFn4 responseHeaderImpl event name value true

foreign import responseHeaderImpl :: EffectFn4 RequestEvent String String Boolean Unit

-- | A fresh typed request slot. Share the key between writers and readers.
foreign import data LocalKey :: Type -> Type

type role LocalKey nominal

localKey :: forall a. String -> Effect (LocalKey a)
localKey = runEffectFn1 localKeyImpl

foreign import localKeyImpl :: forall a. EffectFn1 String (LocalKey a)

getLocal :: forall a. LocalKey a -> RequestEvent -> Effect (Maybe a)
getLocal key event = map _.value <<< toMaybe <$> runEffectFn2 getLocalImpl event key

setLocal :: forall a. LocalKey a -> a -> RequestEvent -> Effect Unit
setLocal key value event = runEffectFn3 setLocalImpl event key value

foreign import getLocalImpl :: forall a. EffectFn2 RequestEvent (LocalKey a) (Nullable { value :: a })

foreign import setLocalImpl :: forall a. EffectFn3 RequestEvent (LocalKey a) a Unit

-- | A static schema shared by middleware and server functions, even when
-- | compiled in separate bundles. Each namespace belongs to one application.
-- | For handles that cannot be encoded, allocate a LocalKey in Effect.
data Registry (namespace :: Symbol) (schema :: Row Type) = Registry String (Record schema)

type role Registry nominal nominal

registry :: forall @namespace schema list row. IsSymbol namespace => RL.RowToList schema list => Fields list schema row => Record schema -> Registry namespace schema
registry = Registry (reflectSymbol (Proxy :: Proxy namespace))

readLocal
  :: forall @name namespace schema rest a
   . IsSymbol name
  => Row.Cons name (Codec a) rest schema
  => Row.Lacks name rest
  => Registry namespace schema
  -> RequestEvent
  -> Effect (Maybe a)
readLocal (Registry namespace schema) event = do
  let label = Proxy :: Proxy name
  let name = reflectSymbol label
  stored <- toMaybe <$> runEffectFn3 readLocalImpl event namespace name
  case stored of
    Nothing -> pure Nothing
    Just entry -> either (\err -> throw ("Invalid local " <> namespace <> "." <> name <> ": " <> err))
      (pure <<< Just)
      (decode (Record.get label schema) entry.value)

writeLocal
  :: forall @name namespace schema rest a
   . IsSymbol name
  => Row.Cons name (Codec a) rest schema
  => Row.Lacks name rest
  => Registry namespace schema
  -> a
  -> RequestEvent
  -> Effect Unit
writeLocal (Registry namespace schema) value event =
  runEffectFn4 writeLocalImpl event namespace (reflectSymbol label) (encode (Record.get label schema) value)
  where
  label = Proxy :: Proxy name

foreign import readLocalImpl :: EffectFn3 RequestEvent String String (Nullable { value :: Json })
foreign import writeLocalImpl :: EffectFn4 RequestEvent String String Json Unit
