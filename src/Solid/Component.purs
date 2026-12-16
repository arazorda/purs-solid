-- | A component's body runs once per use, in `Setup`. Props are a plain
-- | record: pass `Accessor`s for values that change.
module Solid.Component
  ( Component
  , ComponentFor
  , module Environments
  , browserComponent
  , serverComponent
  , component
  , scoped
  , region
  , setup
  , module Ownership
  , element
  , children
  , childrenArray
  , createUniqueId
  , lazy
  , clientOnly
  , preload
  ) where

import Prelude

import Data.Function.Uncurried (runFn2)
import Effect (Effect)
import Effect.Uncurried (runEffectFn1)
import Prim.Row as Row
import Solid.Internal.Scope (class CanWrite, write)
import Solid.Internal.Setup (Owned) as Ownership
import Solid.Internal.Setup (Owned(..), Setup, SetupFor(..), runSetup)
import Solid.Internal.View (View, Browser, Server, Universal, ComponentRep, JSX, childrenArrayImpl, childrenImpl, clientOnlyImpl, componentElement, componentRep, lazyImpl, preloadImpl)
import Solid.Internal.View (View, Browser, Server, Universal) as Environments
import Solid.Signal (Accessor)

type ComponentFor env props = ComponentRep env props
type Component props = ComponentFor Universal props

browserComponent :: forall props. ({ | props } -> SetupFor Browser JSX) -> ComponentFor Browser { | props }
browserComponent render = componentRep (runSetup <<< render)

serverComponent :: forall props. ({ | props } -> SetupFor Server JSX) -> ComponentFor Server { | props }
serverComponent render = componentRep (runSetup <<< render)

component :: forall props. ({ | props } -> Setup JSX) -> Component { | props }
component render = componentRep (runSetup <<< render)

-- | Only the rendered view leaves a component region. No caller chooses s.
scoped :: forall props. (forall s. { | props } -> Owned s JSX) -> Component { | props }
scoped render = component \props -> region (render props)

-- | Also suitable for keyed branches and other owner-producing callbacks.
region :: (forall s. Owned s JSX) -> Setup JSX
region program = case program of Owned work -> work

setup :: forall s a. Setup a -> Owned s a
setup = Owned

element :: forall env props. ComponentFor env { | props } -> { | props } -> View env
element = runFn2 componentElement

-- | Resolves children once, so a component can inspect or place them without
-- | re-creating them.
children :: Setup JSX -> Setup (Accessor JSX)
children resolve = Setup (runEffectFn1 childrenImpl (runSetup resolve))

-- | Like `children`, as the list of resolved children (a fragment is flattened).
childrenArray :: Setup JSX -> Setup (Accessor (Array JSX))
childrenArray resolve = Setup (runEffectFn1 childrenArrayImpl (runSetup resolve))

-- | A unique id, stable between server render and hydration.
createUniqueId :: Setup String
createUniqueId = Setup createUniqueIdImpl

foreign import createUniqueIdImpl :: Effect String

-- | Pass an imported component directly so Vite can split its module.
-- | Supply a fallback at the call site. All other props come from the export.
lazy :: forall props. Row.Lacks "fallback" props => Component { | props } -> Component { fallback :: JSX | props }
lazy = lazyImpl

-- | Like lazy, but the server always renders the fallback.
clientOnly :: forall props. Row.Lacks "fallback" props => ComponentFor Browser { | props } -> Component { fallback :: JSX | props }
clientOnly = clientOnlyImpl

-- | Starts loading a `lazy` or `clientOnly` component early (e.g. on hover).
-- | Does nothing for other components.
preload :: forall m props. CanWrite m => Component props -> m Unit
preload = write <<< runEffectFn1 preloadImpl
