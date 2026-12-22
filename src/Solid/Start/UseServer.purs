-- | Re-exporting this module makes a module a server module, the PureScript
-- | form of a `"use server"` file: `purs-solid/vite` keeps its code out of the
-- | browser, where each `ServerFunction` it exports becomes a request. It can
-- | export only server functions and types.
-- |
-- | ```purescript
-- | module App.Api (module Solid.Start.UseServer, saveTodo) where
-- |
-- | import Solid.Start.UseServer (useServer)
-- |
-- | saveTodo :: ServerFunction Write NewTodo { id :: Int }
-- | saveTodo = serverMutation Db.insert
-- | ```
module Solid.Start.UseServer
  ( UseServer
  , useServer
  ) where

data UseServer = UseServer

useServer :: UseServer
useServer = UseServer
