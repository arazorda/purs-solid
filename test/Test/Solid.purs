module Test.Solid
  ( module Exports
  , catches
  , reports
  , shows
  , newLog
  , Log
  , write
  , logged
  ) where

import Prelude

import Control.Monad.Error.Class (throwError, try)
import Data.Array as Array
import Data.Either (either)
import Data.Maybe (isJust)
import Data.String (Pattern(..), joinWith, stripPrefix)
import Effect.Aff (Aff, error)
import Effect.Class (class MonadEffect, liftEffect)
import Effect.Ref (Ref)
import Effect.Ref as Ref
import Solid.Test (Mounted, click, collectDiagnostics, element, html, input, mount, mountWith, settle, wait) as Exports
import Solid.Test (Mounted, collectDiagnostics, html, settle)
import Test.Spec (Spec, it)
import Test.Spec.Assertions (shouldEqual)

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

shows :: String -> Mounted -> Aff Unit
shows expected mounted = html mounted >>= (_ `shouldEqual` expected)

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
