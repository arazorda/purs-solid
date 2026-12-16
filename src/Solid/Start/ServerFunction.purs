module Solid.Start.ServerFunction
  ( serverQuery
  , serverQueryWithEvent
  , serverReply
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
import Effect.Aff (Aff, effectCanceler, error, makeAff, throwError)
import Effect.Class (liftEffect)
import Effect.Exception (Error)
import Effect.Uncurried (EffectFn1, EffectFn5, mkEffectFn1, runEffectFn5)
import Prim.Row as Row
import Solid.Internal.Reply (Reply)
import Solid.Internal.Scope (Load(..))
import Solid.Internal.Serializable (class Serializable, decodeAff, wire)
import Solid.Internal.Serializable (class Serializable) as Exports
import Solid.Internal.ServerFunction (Endpoint, ServerQuery, ServerMutation, ServerReply, Read, checked, runRead)
import Solid.Internal.ServerFunction (ServerQuery, ServerMutation, ServerReply, Read) as Exports
import Solid.Start.RequestEvent (RequestEvent, getRequestEvent)

-- | Use a record for several arguments.
serverQuery :: forall a b. Serializable a => Serializable b => (a -> Read b) -> ServerQuery a b
serverQuery run = serverFunctionImpl (\raw -> fromAff (decodeAff raw >>= runRead <<< run <#> wire.encode))

serverMutation :: forall a b. Serializable a => Serializable b => (a -> Aff b) -> ServerMutation a b
serverMutation run = serverFunctionImpl (\raw -> fromAff (decodeAff raw >>= run <#> wire.encode))

-- | Router mutations preserve redirects and response headers. Only the
-- | payload of a value-carrying response passes through the wire codec.
serverReply :: forall a b. Serializable a => Serializable b => (a -> Aff (Reply b)) -> ServerReply a b
serverReply run = mutationImpl \raw -> fromAff do
  result <- decodeAff raw >>= run
  pure (encodeReply wire.encode result)

foreign import encodeReply :: forall b. (b -> Json) -> Reply b -> Reply Json
foreign import mutationImpl :: forall a b. (Json -> Effect (Promise (Reply Json))) -> ServerReply a b

-- | A server function that also gets the request it runs in.
serverQueryWithEvent
  :: forall a b. Serializable a => Serializable b => (RequestEvent -> a -> Read b) -> ServerQuery a b
serverQueryWithEvent run = serverFunctionImpl \argument -> fromAff do
  event <- liftEffect getRequestEvent >>= maybe (throwError (error "purs-solid: server function called outside of a request")) pure
  decodeAff argument >>= runRead <<< run event <#> wire.encode

-- | Runs directly on the server and over the network from the client.
-- | Killing the fiber aborts the request.
call :: forall mode a b. Serializable a => Serializable b => Endpoint mode a b -> a -> Aff b
call = callWith {}

-- | Cancellable server work for createAsync.
load :: forall a b. Serializable a => Serializable b => ServerQuery a b -> a -> Load b
load fn = Load <<< call fn

type CallOptions =
  ( -- | Let the request outlive the page (e.g. during `pagehide`).
    keepalive :: Boolean
  )

-- | Takes any subset of `CallOptions`.
callWith
  :: forall mode a b given missing
   . Serializable a
  => Serializable b
  => Row.Union given missing CallOptions
  => { | given }
  -> Endpoint mode a b
  -> a
  -> Aff b
callWith options fn argument = decodeAff =<< makeAff \done -> do
  cancel <- runEffectFn5 callImpl options (checked fn) (wire.encode argument)
    (mkEffectFn1 (done <<< Right))
    (mkEffectFn1 (done <<< Left))
  pure (effectCanceler cancel)

foreign import serverFunctionImpl :: forall mode a b. (Json -> Effect (Promise Json)) -> Endpoint mode a b

foreign import callImpl
  :: forall options mode a b
   . EffectFn5 { | options } (Endpoint mode a b) Json (EffectFn1 Json Unit) (EffectFn1 Error Unit) (Effect Unit)
