module Examples.StartMode.Middleware
  ( middleware
  , locals
  ) where

import Prelude

import Effect.Class (liftEffect)
import Solid.Codec as Codec
import Solid.Start.Middleware (MiddlewareFn)
import Solid.Start.Middleware as Middleware
import Solid.Start.RequestEvent (Registry, registry, writeLocal, setResponseHeader)

locals :: Registry "start-mode" (greeter :: Codec.Codec String)
locals = registry @"start-mode" { greeter: Codec.string }

middleware :: MiddlewareFn
middleware = Middleware.middleware \event request next -> do
  liftEffect do
    writeLocal @"greeter" locals "the server" event
    setResponseHeader "x-middleware" "purs-solid" event
  next request
