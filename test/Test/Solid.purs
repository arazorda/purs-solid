module Test.Solid
  ( catches
  , reports
  , settle
  , wait
  , Mounted
  , mount
  , mountWith
  , html
  , shows
  , element
  , click
  , input
  , newLog
  , Log
  , write
  , logged
  ) where

import Prelude

import Control.Monad.Error.Class (throwError, try)
import Data.Array as Array
import Data.Either (either)
import Data.Foldable (for_)
import Data.Maybe (isJust)
import Data.String (Pattern(..), joinWith, stripPrefix)
import Effect (Effect)
import Effect.Aff (Aff, Milliseconds(..), delay, error)
import Effect.Class (class MonadEffect, liftEffect)
import Effect.Ref (Ref)
import Effect.Ref as Ref
import Effect.Uncurried (EffectFn1, EffectFn2, runEffectFn1, runEffectFn2)
import Solid.JSX (JSX)
import Solid.Reactivity (flush)
import Solid.Web as Web
import Test.Spec (Spec, it)
import Test.Spec.Assertions (shouldEqual)
import Web.DOM.Element (Element)
import Web.HTML.HTMLElement as HTMLElement

-- | A test named after the bug it catches. It also fails on any diagnostic
-- | that Solid's dev build reports.
catches :: String -> Aff Unit -> Spec Unit
catches bug body = it bug do
  stop <- liftEffect collectDiagnostics
  outcome <- try (body *> settle)
  diagnostics <- liftEffect stop
  either throwError pure outcome
  unless (Array.null diagnostics) $ throwError $ error $ joinWith "\n" diagnostics

-- | Expects a diagnostic.
reports :: String -> Aff Unit -> Aff Unit
reports code body = do
  stop <- liftEffect collectDiagnostics
  _ <- try (body *> settle)
  diagnostics <- liftEffect stop
  Array.any (isJust <<< stripPrefix (Pattern code)) diagnostics `shouldEqual` true

foreign import collectDiagnostics :: Effect (Effect (Array String))

-- | Applies pending writes, lets queued work run, and applies what it wrote.
settle :: Aff Unit
settle = liftEffect flush *> delay (Milliseconds 0.0) *> liftEffect flush

wait :: Number -> Aff Unit
wait ms = settle *> delay (Milliseconds ms) *> settle

type Mounted = { root :: Element, dispose :: Effect Unit }

mount :: JSX -> Aff Mounted
mount = mountWith Web.render

mountWith :: (JSX -> Element -> Effect (Effect Unit)) -> JSX -> Aff Mounted
mountWith render view = liftEffect (runEffectFn2 mountImpl render view) <* settle

html :: Mounted -> Aff String
html { root } = settle *> liftEffect (runEffectFn1 htmlImpl root)

shows :: String -> Mounted -> Aff Unit
shows expected mounted = html mounted >>= (_ `shouldEqual` expected)

element :: String -> Mounted -> Aff Element
element selector { root } = settle *> liftEffect (runEffectFn2 elementImpl selector root)

click :: String -> Mounted -> Aff Unit
click selector mounted = do
  target <- element selector mounted
  liftEffect $ for_ (HTMLElement.fromElement target) HTMLElement.click
  settle

input :: String -> String -> Mounted -> Aff Unit
input selector text mounted = do
  target <- element selector mounted
  liftEffect $ runEffectFn2 inputImpl text target
  settle

foreign import mountImpl :: EffectFn2 (JSX -> Element -> Effect (Effect Unit)) JSX Mounted
foreign import htmlImpl :: EffectFn1 Element String
foreign import elementImpl :: EffectFn2 String Element Element
foreign import inputImpl :: EffectFn2 String Element Unit

type Log = Ref (Array String)

newLog :: Aff Log
newLog = liftEffect (Ref.new [])

write :: forall m. MonadEffect m => Log -> String -> m Unit
write log entry = liftEffect (Ref.modify_ (_ <> [ entry ]) log)

-- | The entries since the last call.
logged :: Array String -> Log -> Aff Unit
logged expected log = do
  settle
  entries <- liftEffect (Ref.read log <* Ref.write [] log)
  entries `shouldEqual` expected
