module Examples.StartMode.Api
  ( module Solid.Start.UseServer
  , greet
  , signUp
  ) where

import Prelude

import Data.Maybe (fromMaybe, maybe)
import Effect.Class (liftEffect)
import Examples.StartMode.Middleware (greeter)
import Solid.Router (href)
import Solid.Router.Action (getField)
import Solid.Start.RequestEvent (getLocal, getRequestEvent)
import Solid.Start.Response (Reply, redirect, reply)
import Solid.Start.ServerFunction (ServerFunction, serverFunction)
import Solid.Start.UseServer (useServer)
import Web.XHR.FormData (FormData)

greet :: ServerFunction String String
greet = serverFunction \name -> liftEffect do
  from <- getRequestEvent >>= maybe (pure mempty) (getLocal greeter)
  pure $ "hello " <> name <> ", from " <> fromMaybe "nowhere" from

signUp :: ServerFunction FormData (Reply String)
signUp = serverFunction \form -> liftEffect $ getField "name" form <#> maybe (reply "no name") case _ of
  "" -> reply "a name is required"
  name -> redirect $ href @"/welcome/:name" { name }
