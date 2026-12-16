-- | Explicit interop escapes. These functions bypass Solid's phase, tracking
-- | and trust checks. Keep them at audited integration boundaries.
module Solid.Unsafe (liftSetup, sample, untrack, sink, cleanup, load, trustHtml, codec) where

import Prelude

import Data.Argonaut.Core (Json)
import Data.Either (Either)
import Effect (Effect)
import Effect.Aff (Aff)
import Solid.Internal.Codec (Codec(..))
import Solid.Internal.Html (TrustedHtml(..))
import Solid.Internal.Scope (Sink(..), Cleanup(..), Load(..))
import Solid.Internal.Setup (Setup(..))
import Solid.Internal.Tracked (class Tracked, Accessor, fromAccessor, toAccessor)
import Solid.Signal (getCommitted)

liftSetup :: forall a. Effect a -> Setup a
liftSetup = Setup

sample :: forall a. Accessor a -> Setup a
sample = Setup <<< getCommitted <<< untrack

untrack :: forall f a. Tracked f => f a -> f a
untrack = fromAccessor <<< untrackImpl <<< toAccessor

foreign import untrackImpl :: forall a. Accessor a -> Accessor a

sink :: forall a. Effect a -> Sink a
sink = Sink

cleanup :: Effect Unit -> Cleanup Unit
cleanup = Cleanup

load :: forall a. Aff a -> Load a
load = Load

trustHtml :: String -> TrustedHtml
trustHtml = TrustedHtml

-- | The caller is responsible for round trips and validating untrusted input.
codec :: forall a. (a -> Json) -> (Json -> Either String a) -> Codec a
codec encode decode = Codec { encode, decode }
