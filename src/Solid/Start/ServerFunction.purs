-- | Functions that run on the server and can be called from the browser. The
-- | argument is decoded before `run` sees it, but anyone can call a server
-- | function: check who is asking inside it.
module Solid.Start.ServerFunction
  ( ServerFunction
  , serverFunction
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
import Solid.Internal.Serializable (class Serializable, decodeEffect, encode)
import Solid.Internal.Serializable (class Serializable) as Exports

foreign import data ServerFunction :: Type -> Type -> Type

type role ServerFunction nominal nominal

-- | Define it at the top level of a module that re-exports
-- | `Solid.Start.UseServer`. Use a record for several arguments.
serverFunction :: forall a b. Serializable a => Serializable b => (a -> Aff b) -> ServerFunction a b
serverFunction run = serverFunctionImpl \input -> fromAff (encode <$> (liftEffect (decodeEffect input) >>= run))

foreign import serverFunctionImpl :: forall a b. (Json -> Effect (Promise Json)) -> ServerFunction a b

-- | On the server this is a plain call, and in the browser a request.
call :: forall a b. Serializable a => Serializable b => ServerFunction a b -> a -> Aff b
call fn argument = toAffE (runEffectFn2 callImpl fn (encode argument)) >>= liftEffect <<< decodeEffect

foreign import callImpl :: forall a b. EffectFn2 (ServerFunction a b) Json (Promise Json)
