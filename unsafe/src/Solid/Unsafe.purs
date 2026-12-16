-- | Explicit interop escapes. These functions bypass Solid's phase, tracking
-- | and trust checks. Keep them at audited integration boundaries.
module Solid.Unsafe (module Roots, module Owners, readAdapter, liftSetup, sample, untrack, sink, cleanup, load, trustHtml, codec, customBinding, event, element, setAttribute) where

import Prelude

import Data.Argonaut.Core (Json)
import Data.Either (Either)
import Data.Tuple.Nested ((/\))
import Effect (Effect)
import Effect.Aff (Aff)
import Solid.Internal.Codec (Codec(..), problem)
import Data.Bifunctor (lmap)
import Solid.Internal.ServerFunction (Read(..))
import Solid.Internal.Html (TrustedHtml(..))
import Solid.Internal.Owner (Owner, getOwner, runWithOwner) as Owners
import Solid.Internal.Props (class Children, class UntypedProps, untypedElement)
import Solid.Internal.View (JSX, htmlNamespace)
import Web.DOM.Element as Element
import Solid.Internal.Root (RootOptions, createRoot, createRootWith, withRoot) as Roots
import Solid.Internal.Scope (Sink(..), Cleanup(..), Load(..), Event, EventFor(..))
import Solid.Internal.Setup (Setup, SetupFor(..))
import Solid.Internal.Tracked (class Tracked, Accessor, fromAccessor, toAccessor)
import Solid.Signal (getCommitted, Setter, Binding, Signal)

-- | Only for an audited read-only backend.
readAdapter :: forall a. Aff a -> Read a
readAdapter = Read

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
codec encode decode = Codec { encode, decode: lmap problem <<< decode }

customBinding :: forall a. Accessor a -> Setter a -> Binding a

customBinding value setter = bindTuple (value /\ setter)

foreign import bindTuple :: forall a. Signal a -> Binding a

event :: forall a. Effect a -> Event a
event = Event

element :: forall props children. UntypedProps props => Children children => String -> Record props -> children -> JSX
element = untypedElement htmlNamespace

setAttribute :: String -> String -> Element.Element -> Sink Unit
setAttribute name value = Sink <<< Element.setAttribute name value
