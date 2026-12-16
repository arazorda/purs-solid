-- region server-function
module App.Api
  ( module Solid.Start.UseServer
  , greet
  ) where

import Prelude

import Solid.Start.ServerFunction as Server
import Solid.Start.UseServer (useServer)

greet :: Server.ServerQuery String String
greet = Server.serverQuery \name ->
  pure ("Hello, " <> name)
-- endregion
