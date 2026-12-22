-- | The current request, in middleware, server functions and server rendering.
module Solid.Start.RequestEvent
  ( RequestEvent
  , getRequestEvent
  , request
  , cookies
  , CookieOptions
  , DeleteCookieOptions
  , setCookie
  , deleteCookie
  , setResponseStatus
  , setResponseHeader
  , appendResponseHeader
  , getNonce
  , setNonce
  , RenderMode(..)
  , setRenderMode
  , LocalKey
  , localKey
  , getLocal
  , setLocal
  ) where

import Prelude

import Data.DateTime (DateTime)
import Data.DateTime.Instant (fromDateTime, unInstant)
import Data.Maybe (Maybe)
import Data.Nullable (Nullable, toMaybe)
import Data.Time.Duration (Milliseconds(..))
import Effect (Effect)
import Effect.Uncurried (EffectFn1, EffectFn2, EffectFn3, EffectFn4, runEffectFn1, runEffectFn2, runEffectFn3, runEffectFn4)
import Foreign.Object (Object)
import Prim.Row as Row
import Web.Fetch.Request (Request)

foreign import data RequestEvent :: Type

-- | `Nothing` in the browser.
getRequestEvent :: Effect (Maybe RequestEvent)
getRequestEvent = toMaybe <$> getRequestEventImpl

foreign import getRequestEventImpl :: Effect (Nullable RequestEvent)
foreign import request :: RequestEvent -> Request
foreign import cookies :: RequestEvent -> Object String

type CookieOptions =
  ( path :: String
  , domain :: String
  -- | In seconds. `0` deletes the cookie.
  , maxAge :: Int
  -- | Expiry timestamp (UTC).
  , expires :: DateTime
  , httpOnly :: Boolean
  , secure :: Boolean
  -- | `"lax"`, `"strict"` or `"none"`.
  , sameSite :: String
  -- | Emit the `Partitioned` (CHIPS) attribute.
  , partitioned :: Boolean
  )

type DeleteCookieOptions =
  ( path :: String
  , domain :: String
  , httpOnly :: Boolean
  , secure :: Boolean
  -- | `"lax"`, `"strict"` or `"none"`.
  , sameSite :: String
  -- | Emit the `Partitioned` (CHIPS) attribute.
  , partitioned :: Boolean
  )

-- | Takes any subset of `CookieOptions`. The defaults are path `/`, `HttpOnly`,
-- | `Secure` and `SameSite=Lax`.
setCookie :: forall given missing. Row.Union given missing CookieOptions => { | given } -> String -> String -> RequestEvent -> Effect Unit
setCookie options name value event = runEffectFn4 setCookieImpl event name value (convertExpires toEpochMs options)

-- | Deletes a cookie by setting `maxAge: 0` with an empty value.
deleteCookie :: forall given missing. Row.Union given missing DeleteCookieOptions => { | given } -> String -> RequestEvent -> Effect Unit
deleteCookie options name event = runEffectFn3 deleteCookieImpl event name options

toEpochMs :: DateTime -> Number
toEpochMs dt = case unInstant (fromDateTime dt) of
  Milliseconds ms -> ms

foreign import convertExpires :: forall options. (DateTime -> Number) -> { | options } -> { | options }
foreign import setCookieImpl :: forall options. EffectFn4 RequestEvent String String { | options } Unit
foreign import deleteCookieImpl :: forall options. EffectFn3 RequestEvent String { | options } Unit

-- | For middleware and server functions. While rendering, use
-- | `Solid.Start.Response.httpStatus`.
setResponseStatus :: Int -> RequestEvent -> Effect Unit
setResponseStatus status event = runEffectFn2 setResponseStatusImpl event status

setResponseHeader :: String -> String -> RequestEvent -> Effect Unit
setResponseHeader name value event = runEffectFn3 setResponseHeaderImpl event name value

-- | Appends a value to a response header without overwriting earlier values.
appendResponseHeader :: String -> String -> RequestEvent -> Effect Unit
appendResponseHeader name value event = runEffectFn3 appendResponseHeaderImpl event name value

-- | The CSP nonce configured for this request, if any.
getNonce :: RequestEvent -> Effect (Maybe String)
getNonce event = toMaybe <$> runEffectFn1 getNonceImpl event

-- | Sets the per-request CSP nonce (call in middleware before `next`).
setNonce :: String -> RequestEvent -> Effect Unit
setNonce nonce event = runEffectFn2 setNonceImpl event nonce

data RenderMode = Stream | Async

derive instance Eq RenderMode

-- | Overrides how Start mode renders this request (`Async` buffers until all
-- | boundaries settle, useful for crawlers/no-JS clients). Call in middleware
-- | before `next`.
setRenderMode :: RenderMode -> RequestEvent -> Effect Unit
setRenderMode mode event = runEffectFn2 setRenderModeImpl event case mode of
  Stream -> "stream"
  Async -> "async"

foreign import setResponseStatusImpl :: EffectFn2 RequestEvent Int Unit
foreign import setResponseHeaderImpl :: EffectFn3 RequestEvent String String Unit
foreign import appendResponseHeaderImpl :: EffectFn3 RequestEvent String String Unit
foreign import getNonceImpl :: EffectFn1 RequestEvent (Nullable String)
foreign import setNonceImpl :: EffectFn2 RequestEvent String Unit
foreign import setRenderModeImpl :: EffectFn2 RequestEvent String Unit

-- | A value that middleware attaches to the request, such as the user.
foreign import data LocalKey :: Type -> Type

type role LocalKey nominal

-- | Define it at the top level: each key is distinct, whatever its name.
foreign import localKey :: forall a. String -> LocalKey a

getLocal :: forall a. LocalKey a -> RequestEvent -> Effect (Maybe a)
getLocal key event = map _.value <<< toMaybe <$> runEffectFn2 getLocalImpl event key

setLocal :: forall a. LocalKey a -> a -> RequestEvent -> Effect Unit
setLocal key value event = runEffectFn3 setLocalImpl event key { value }

foreign import getLocalImpl :: forall a. EffectFn2 RequestEvent (LocalKey a) (Nullable { value :: a })
foreign import setLocalImpl :: forall a. EffectFn3 RequestEvent (LocalKey a) { value :: a } Unit
