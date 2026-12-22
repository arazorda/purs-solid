-- | Functions that run on the server and can be called from the browser. The
-- | argument is decoded before `run` sees it, but anyone can call a server
-- | function: check who is asking inside it.
module Solid.Start.ServerFunction
  ( ServerFunction
  , Access
  , Read
  , Write
  , serverQuery
  , serverMutation
  , call
  , module Exports
  ) where

import Prelude

import Control.Promise (Promise, fromAff, toAffE)
import Data.Argonaut.Core (Json)
import Effect (Effect)
import Effect.Aff (Aff)
import Effect.Class (liftEffect)
import Effect.Uncurried (EffectFn2, runEffectFn2)
import Solid.Internal.Serializable (class Serializable, Browser, Server, decodeEffect, encode)
import Solid.Internal.Serializable (class Serializable, Browser, Server) as Exports

-- | Whether a function changes anything. The browser may run a `Read` early,
-- | twice, or from a link on another site.
data Access

foreign import data Read :: Access
foreign import data Write :: Access

foreign import data ServerFunction :: Access -> Type -> Type -> Type

type role ServerFunction nominal nominal nominal

-- | A function that only reads, for `Solid.Router.Query`. Define it at the top
-- | level of a module that re-exports `Solid.Start.UseServer`. Use a record for
-- | several arguments.
serverQuery :: forall a b. Serializable Browser a => Serializable Server b => (a -> Aff b) -> ServerFunction Read a b
serverQuery = serverFunction

-- | A function that may change something, for `call` and `Solid.Router.Action`.
serverMutation :: forall a b. Serializable Browser a => Serializable Server b => (a -> Aff b) -> ServerFunction Write a b
serverMutation = serverFunction

serverFunction :: forall access a b. Serializable Browser a => Serializable Server b => (a -> Aff b) -> ServerFunction access a b
serverFunction run = serverFunctionImpl \input -> fromAff (encode @Server <$> (liftEffect (decodeEffect @Browser input) >>= run))

foreign import serverFunctionImpl :: forall access a b. (Json -> Effect (Promise Json)) -> ServerFunction access a b

-- | On the server this is a plain call, and in the browser a request.
call :: forall access a b. Serializable Browser a => Serializable Server b => ServerFunction access a b -> a -> Aff b
call fn argument = toAffE (runEffectFn2 callImpl fn (encode @Browser argument)) >>= liftEffect <<< decodeEffect @Server

foreign import callImpl :: forall access a b. EffectFn2 (ServerFunction access a b) Json (Promise Json)
