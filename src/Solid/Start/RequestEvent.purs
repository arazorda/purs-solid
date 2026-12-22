-- | The current request, in middleware, server functions and server rendering.
module Solid.Start.RequestEvent
  ( RequestEvent
  , getRequestEvent
  , request
  , cookies
  , CookieOptions
  , setCookie
  , setResponseStatus
  , setResponseHeader
  , LocalKey
  , localKey
  , getLocal
  , setLocal
  ) where

import Prelude

import Data.Maybe (Maybe)
import Data.Nullable (Nullable, toMaybe)
import Effect (Effect)
import Effect.Uncurried (EffectFn2, EffectFn3, EffectFn4, runEffectFn2, runEffectFn3, runEffectFn4)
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
  , httpOnly :: Boolean
  , secure :: Boolean
  -- | `"lax"`, `"strict"` or `"none"`.
  , sameSite :: String
  )

-- | Takes any subset of `CookieOptions`. The defaults are path `/`, `HttpOnly`,
-- | `Secure` and `SameSite=Lax`.
setCookie :: forall given missing. Row.Union given missing CookieOptions => { | given } -> String -> String -> RequestEvent -> Effect Unit
setCookie options name value event = runEffectFn4 setCookieImpl event name value options

foreign import setCookieImpl :: forall options. EffectFn4 RequestEvent String String { | options } Unit

-- | For middleware and server functions. While rendering, use
-- | `Solid.Start.Response.httpStatus`.
setResponseStatus :: Int -> RequestEvent -> Effect Unit
setResponseStatus status event = runEffectFn2 setResponseStatusImpl event status

setResponseHeader :: String -> String -> RequestEvent -> Effect Unit
setResponseHeader name value event = runEffectFn3 setResponseHeaderImpl event name value

foreign import setResponseStatusImpl :: EffectFn2 RequestEvent Int Unit
foreign import setResponseHeaderImpl :: EffectFn3 RequestEvent String String Unit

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
