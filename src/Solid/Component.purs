-- | A component is a function from props to `JSX` whose body runs once per use.
-- |
-- | ```purescript
-- | counter :: { start :: Int } -> JSX
-- | counter = component \{ start } -> do
-- |   count /\ setCount <- createSignal start
-- |   pure $ H.button { onClick: \_ -> modify setCount (_ + 1) } (show <$> count)
-- | ```
-- |
-- | Props don't change: pass an `Accessor` for a value that does.
module Solid.Component
  ( component
  , setup
  , createUniqueId
  , lazy
  , clientOnly
  ) where

import Prelude

import Data.Function.Uncurried (Fn2, runFn2)
import Effect (Effect)
import Solid.Internal.Setup (Setup(..), runSetup)
import Solid.JSX (JSX)

component :: forall props. (props -> Setup JSX) -> props -> JSX
component render = runFn2 componentImpl (runSetup <<< render)

-- | A component without props, e.g. for a list row with its own state.
setup :: Setup JSX -> JSX
setup body = component (const body) unit

foreign import componentImpl :: forall props. Fn2 (props -> Effect JSX) props JSX

-- | A unique id, the same on the server and in the browser.
createUniqueId :: Setup String
createUniqueId = Setup createUniqueIdImpl

foreign import createUniqueIdImpl :: Effect String

-- | `lazy Settings.page` loads the component's module when it's first rendered,
-- | under the nearest `loading`. `purs-solid/vite` splits the bundle at calls
-- | written this way, with an imported component as the argument.
foreign import lazy :: forall props. (props -> JSX) -> props -> JSX

-- | Like `lazy`, but the server renders the fallback instead.
foreign import clientOnly :: forall props. (props -> JSX) -> JSX -> props -> JSX
