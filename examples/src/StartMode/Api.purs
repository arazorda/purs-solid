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
import Solid.Start.ServerFunction (Read, ServerFunction, Write, serverMutation, serverQuery)
import Solid.Start.UseServer (useServer)
import Web.XHR.FormData (FormData)

greet :: ServerFunction Read String String
greet = serverQuery \name -> liftEffect do
  from <- getRequestEvent >>= maybe (pure mempty) (getLocal greeter)
  pure $ "hello " <> name <> ", from " <> fromMaybe "nowhere" from

signUp :: ServerFunction Write FormData (Reply String)
signUp = serverMutation \form -> liftEffect $ getField "name" form <#> maybe (reply "no name") case _ of
  "" -> reply "a name is required"
  name -> redirect $ href @"/welcome/:name" { name }
