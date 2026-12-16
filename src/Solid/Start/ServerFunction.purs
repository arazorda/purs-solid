-- | Server functions are defined with `serverFunction` in a server module
-- | (see `Solid.Start.UseServer`) and called with `call` from anywhere.
module Solid.Start.ServerFunction
  ( serverFunction
  , serverFunctionWithEvent
  , serverMutation
  , call
  , load
  , CallOptions
  , callWith
  , module Exports
  ) where

import Prelude

import Control.Promise (Promise, fromAff)
import Data.Argonaut.Core (Json)
import Data.Either (Either(..))
import Data.Maybe (maybe)
import Effect (Effect)
import Effect.Aff (Aff, effectCanceler, makeAff)
import Effect.Exception (Error, throw)
import Effect.Uncurried (EffectFn1, EffectFn5, mkEffectFn1, runEffectFn5)
import Prim.Row as Row
import Solid.Internal.Reply (Reply)
import Solid.Internal.Scope (Load(..))
import Solid.Internal.Serializable (class Serializable, decodeAff, wire)
import Solid.Internal.Serializable (class Serializable) as Exports
import Solid.Internal.ServerFunction (ServerFunction, checked)
import Solid.Internal.ServerFunction (ServerFunction) as Exports
import Solid.Start.RequestEvent (RequestEvent, getRequestEvent)

-- | Use a record for several arguments.
serverFunction :: forall a b. Serializable a => Serializable b => (a -> Aff b) -> ServerFunction a b
serverFunction run = serverFunctionImpl (\raw -> fromAff (decodeAff raw >>= run <#> wire.encode))

-- | Router mutations preserve redirects and response headers. Only the
-- | payload of a value-carrying response passes through the wire codec.
serverMutation :: forall a b. Serializable a => Serializable b => (a -> Aff (Reply b)) -> ServerFunction a (Reply b)
serverMutation run = mutationImpl \raw -> fromAff do
  result <- decodeAff raw >>= run
  pure (encodeReply wire.encode result)

foreign import encodeReply :: forall b. (b -> Json) -> Reply b -> Reply Json
foreign import mutationImpl :: forall a b. (Json -> Effect (Promise (Reply Json))) -> ServerFunction a (Reply b)

-- | A server function that also gets the request it runs in.
serverFunctionWithEvent
  :: forall a b. Serializable a => Serializable b => (RequestEvent -> a -> Aff b) -> ServerFunction a b
serverFunctionWithEvent run = serverFunctionImpl \argument ->
  getRequestEvent >>= maybe (throw "purs-solid: server function called outside of a request") \event ->
    fromAff (decodeAff argument >>= run event <#> wire.encode)

-- | Runs directly on the server and over the network from the client.
-- | Killing the fiber aborts the request.
call :: forall a b. Serializable a => Serializable b => ServerFunction a b -> a -> Aff b
call = callWith {}

-- | Cancellable server work for createAsync.
load :: forall a b. Serializable a => Serializable b => ServerFunction a b -> a -> Load b
load fn = Load <<< call fn

type CallOptions =
  ( -- | Let the request outlive the page (e.g. during `pagehide`).
    keepalive :: Boolean
  )

-- | Takes any subset of `CallOptions`.
callWith
  :: forall a b given missing
   . Serializable a
  => Serializable b
  => Row.Union given missing CallOptions
  => { | given }
  -> ServerFunction a b
  -> a
  -> Aff b
callWith options fn argument = decodeAff =<< makeAff \done -> do
  cancel <- runEffectFn5 callImpl options (checked fn) (wire.encode argument)
    (mkEffectFn1 (done <<< Right))
    (mkEffectFn1 (done <<< Left))
  pure (effectCanceler cancel)

foreign import serverFunctionImpl :: forall a b. (Json -> Effect (Promise Json)) -> ServerFunction a b

foreign import callImpl
  :: forall options a b
   . EffectFn5 { | options } (ServerFunction a b) Json (EffectFn1 Json Unit) (EffectFn1 Error Unit) (Effect Unit)
