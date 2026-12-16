module Test.Core.Lifecycle
  ( spec
  ) where

import Prelude

import Data.Either (isLeft)
import Data.Maybe (Maybe(..))
import Data.Tuple.Nested ((/\))
import Effect (Effect)
import Effect.Aff (throwError, try, error)
import Effect.Class (liftEffect)
import Effect.Ref as Ref
import Solid.Lifecycle (onCleanup, onSettled)
import Solid.Owner (getOwner, runWithOwner)
import Solid.Reactivity (createEffect_)
import Solid.Root (createRoot, withRoot)
import Solid.Scope as Scope
import Solid.Signal (createSignal, getCommitted, set)
import Solid.Unsafe (liftSetup, cleanup)
import Test.Solid (expectDiagnostic, settle, solidIt)
import Test.Spec (Spec, describe, it)
import Test.Spec.Assertions (shouldEqual)

logTo :: Ref.Ref (Array String) -> String -> Effect Unit
logTo ref entry = Ref.modify_ (_ <> [ entry ]) ref

spec :: Spec Unit
spec = describe "lifecycle and ownership" do
  solidIt "onCleanup runs on dispose, last registered first" do
    log <- liftEffect (Ref.new [])
    dispose <- liftEffect $ createRoot \dispose -> do
      onCleanup (Scope.cleanupRef (_ <> [ "first" ]) log)
      onCleanup (Scope.cleanupRef (_ <> [ "second" ]) log)
      pure dispose
    liftEffect dispose
    liftEffect (Ref.read log) >>= shouldEqual [ "second", "first" ]

  it "onCleanup reports a reactive write even when disposal runs outside the owner" do
    _ /\ setValue <- liftEffect (createSignal 0)
    dispose <- liftEffect $ createRoot \dispose -> do
      onCleanup (cleanup (set setValue 1))
      pure dispose
    expectDiagnostic "REACTIVE_WRITE_IN_OWNED_SCOPE" (liftEffect dispose)

  solidIt "a cleanup returned from onSettled can write a signal" do
    value /\ setValue <- liftEffect (createSignal 0)
    dispose <- liftEffect $ createRoot \dispose -> do
      onSettled (pure (set setValue 1))
      pure dispose
    settle
    liftEffect dispose
    settle
    liftEffect (getCommitted value) >>= shouldEqual 1

  solidIt "onSettled runs after setup, and its cleanup on dispose" do
    log <- liftEffect (Ref.new [])
    dispose <- liftEffect $ createRoot \dispose -> do
      onSettled do
        logTo log "settled"
        pure (logTo log "settled cleanup")
      liftSetup (logTo log "setup")
      pure dispose
    settle
    liftEffect dispose
    liftEffect (Ref.read log) >>= shouldEqual [ "setup", "settled", "settled cleanup" ]

  solidIt "a root created in Setup is owned by the enclosing owner" do
    log <- liftEffect (Ref.new [])
    dispose <- liftEffect $ createRoot \dispose -> do
      createRoot \_ -> onCleanup (Scope.cleanupRef (_ <> [ "child disposed" ]) log)
      pure dispose
    liftEffect dispose
    liftEffect (Ref.read log) >>= shouldEqual [ "child disposed" ]

  solidIt "runWithOwner creates computations under a captured owner" do
    log <- liftEffect (Ref.new [])
    parts <- liftEffect $ createRoot \dispose -> do
      owner <- getOwner
      value /\ setValue <- createSignal 0
      pure { owner, value, setValue, dispose }
    _ <- liftEffect $ runWithOwner parts.owner do
      createEffect_ parts.value \v -> Scope.modifyRef (_ <> [ show v ]) log
    settle
    liftEffect (set parts.setValue 1)
    settle
    liftEffect parts.dispose
    late <- liftEffect (runWithOwner parts.owner (pure 1))
    shouldEqual late Nothing
    liftEffect (set parts.setValue 2)
    settle
    liftEffect (Ref.read log) >>= shouldEqual [ "0", "1" ]

  it "a signal write smuggled into Setup is reported by Solid" do
    expectDiagnostic "REACTIVE_WRITE_IN_OWNED_SCOPE" do
      liftEffect do
        _ /\ setValue <- createSignal 0
        createRoot \_ -> liftSetup (set setValue 1)

  solidIt "withRoot disposes on failure" do
    released <- liftEffect (Ref.new false)
    result <- try $ withRoot (onCleanup (Scope.cleanupRef (const true) released))
      (\_ -> throwError (error "stop"))
    shouldEqual (isLeft result) true
    liftEffect (Ref.read released) >>= shouldEqual true
