-- | Test utilities for mounting and interacting with `purs-solid` views in a
-- | DOM environment (such as Happy DOM or a browser) and checking Solid's
-- | development diagnostics.
module Solid.Test
  ( Mounted
  , collectDiagnostics
  , settle
  , wait
  , mount
  , mountWith
  , html
  , element
  , click
  , input
  ) where

import Prelude

import Effect (Effect)
import Effect.Aff (Aff, Milliseconds(..), delay)
import Effect.Class (liftEffect)
import Effect.Uncurried (EffectFn1, EffectFn2, runEffectFn1, runEffectFn2)
import Solid.JSX (JSX)
import Solid.Reactivity (flush)
import Solid.Web as Web
import Web.DOM.Element (Element)

type Mounted = { root :: Element, dispose :: Effect Unit }

-- | Subscribes to Solid's dev-build diagnostics (`--conditions=development`)
-- | and returns an effect that stops collecting and returns any warnings/errors.
foreign import collectDiagnostics :: Effect (Effect (Array String))

-- | Applies pending writes, lets queued microtasks run, and flushes again.
settle :: Aff Unit
settle = liftEffect flush *> delay (Milliseconds 0.0) *> liftEffect flush

wait :: Number -> Aff Unit
wait ms = settle *> delay (Milliseconds ms) *> settle

mount :: JSX -> Aff Mounted
mount = mountWith Web.render

mountWith :: (JSX -> Element -> Effect (Effect Unit)) -> JSX -> Aff Mounted
mountWith render view = liftEffect (runEffectFn2 mountImpl render view) <* settle

html :: Mounted -> Aff String
html { root } = settle *> liftEffect (runEffectFn1 htmlImpl root)

element :: String -> Mounted -> Aff Element
element selector { root } = settle *> liftEffect (runEffectFn2 elementImpl selector root)

click :: String -> Mounted -> Aff Unit
click selector mounted = do
  target <- element selector mounted
  liftEffect $ runEffectFn1 clickImpl target
  settle

input :: String -> String -> Mounted -> Aff Unit
input selector text mounted = do
  target <- element selector mounted
  liftEffect $ runEffectFn2 inputImpl text target
  settle

foreign import mountImpl :: EffectFn2 (JSX -> Element -> Effect (Effect Unit)) JSX Mounted
foreign import htmlImpl :: EffectFn1 Element String
foreign import elementImpl :: EffectFn2 String Element Element
foreign import clickImpl :: EffectFn1 Element Unit
foreign import inputImpl :: EffectFn2 String Element Unit
