module Examples.StartMode.Middleware
  ( middleware
  , greeter
  ) where

import Prelude

import Effect.Class (liftEffect)
import Solid.Start.Middleware (MiddlewareFn)
import Solid.Start.Middleware as Middleware
import Solid.Start.RequestEvent (LocalKey, localKey, setLocal, setResponseHeader)

greeter :: LocalKey String
greeter = localKey "greeter"

middleware :: MiddlewareFn
middleware = Middleware.middleware \event request next -> do
  liftEffect do
    setLocal greeter "the server" event
    setResponseHeader "x-middleware" "purs-solid" event
  next request
