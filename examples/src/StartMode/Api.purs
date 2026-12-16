module Examples.StartMode.Api
  ( module Solid.Start.UseServer
  , greet
  ) where

import Prelude

import Data.Maybe (fromMaybe)
import Effect.Aff (Milliseconds(..))
import Solid.Start.Read as Read
import Examples.StartMode.Middleware (locals)
import Solid.Start.ServerFunction (ServerQuery, serverQueryWithEvent)
import Solid.Start.UseServer (useServer)

greet :: ServerQuery String String
greet = serverQueryWithEvent \event name -> do
  Read.delay (Milliseconds 1.0)
  greeter <- Read.local @"greeter" locals event
  pure ("hello " <> name <> ", from " <> fromMaybe "nowhere" greeter)
