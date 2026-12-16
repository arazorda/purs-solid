module Test.Core.Lifecycle
  ( spec
  ) where

import Prelude

import Data.Either (isLeft)
import Data.Maybe (Maybe(..))
import Data.Tuple.Nested ((/\))
import Effect (Effect)
import Effect.Aff as Aff
import Effect.Aff (throwError, try, error)
import Effect.Class (liftEffect)
import Effect.Exception as Exception
import Effect.Ref as Ref
import Solid.Async as Async
import Solid.Event as Event
import Solid.Internal.Scope (runManaged, Cleanup(..), EventFor(..))
import Solid.Action as Action
import Solid.Lifecycle (onCleanup, onSettled)
import Solid.Reactivity (createEffect_, createEffectWith)
import Solid.Root as Root
import Solid.Scope as Scope
import Solid.Signal (createSignal, createSignalWith, getCommitted, set)
import Solid.Unsafe as Unsafe
import Solid.Unsafe (getOwner, runWithOwner, createRoot, withRoot, liftSetup, cleanup)
import Test.Solid (expectDiagnostic, settle, solidIt)
import Test.Spec (Spec, describe, it)
import Test.Spec.Assertions (shouldEqual)

logTo :: Ref.Ref (Array String) -> String -> Effect Unit
logTo ref entry = Ref.modify_ (_ <> [ entry ]) ref

spec :: Spec Unit
spec = describe "lifecycle and ownership" do
  solidIt "identifies feedback across asynchronous task delivery" do
    expectDiagnostic "purs-solid:feedback" do
      dispose <- liftEffect $ createRoot \dispose -> do
        lane <- Event.createTask Event.Latest
        count /\ write <- createSignalWith { name: "count" } 0
        createEffectWith { name: "schedule" } count \n ->
          when (n < 2) case Event.send lane (Async.delay (Aff.Milliseconds 1.0)) (const (set write (n + 1))) of
            Event work -> Scope.perform (Unsafe.sink work)
        pure dispose
      settle
      Aff.delay (Aff.Milliseconds 25.0)
      liftEffect dispose

  solidIt "supersedes stale loads, preserves queue order and allows explicit parallelism" do
    let
      exercise policy = do
        results <- liftEffect (Ref.new [])
        task <- liftEffect $ createRoot \dispose -> do
          lane <- Event.createTask policy
          let
            run ms value = case Event.send lane (Async.delay (Aff.Milliseconds ms)) (const (void (Event.modifyRef (_ <> [ value ]) results))) of
              Event work -> work
          pure { run, dispose }
        liftEffect (task.run 15.0 1 *> task.run 1.0 2)
        Aff.delay (Aff.Milliseconds 45.0)
        liftEffect (task.dispose *> Ref.read results)
    exercise Event.Latest >>= shouldEqual [ 2 ]
    exercise Event.Queue >>= shouldEqual [ 1, 2 ]
    exercise Event.Parallel >>= shouldEqual [ 2, 1 ]

  solidIt "disposal cancels the running load, drops queued work and blocks late delivery" do
    trace <- liftEffect (Ref.new [])
    lane <- liftEffect $ createRoot \dispose -> do
      task <- Event.createTask Event.Queue
      let
        work = Unsafe.load $ Aff.finally (liftEffect (logTo trace "released")) do
          liftEffect (logTo trace "started")
          Aff.delay (Aff.Milliseconds 20.0)
        Event submit = Event.send task work (const (void (Event.modifyRef (_ <> [ "done" ]) trace)))
      pure { submit, dispose }
    liftEffect (lane.submit *> lane.submit *> lane.dispose)
    Aff.delay (Aff.Milliseconds 35.0)
    liftEffect (Ref.read trace) >>= shouldEqual [ "started", "released" ]

  solidIt "a cancelled transaction cannot resume a suspended write" do
    value /\ setter <- liftEffect (createSignal 0)
    lane <- liftEffect $ createRoot \dispose -> do
      task <- Event.createTask Event.Latest
      let
        save _ = Action.await (Async.delay (Aff.Milliseconds 10.0)) *> set setter 1
        Event submit = Action.dispatch task save unit (const (set setter 2))
      pure { submit, dispose }
    liftEffect (lane.submit *> lane.dispose)
    Aff.delay (Aff.Milliseconds 25.0)
    settle
    liftEffect (getCommitted value) >>= shouldEqual 0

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

  solidIt "onSettled runs after setup, and its cleanup on dispose" do
    log <- liftEffect (Ref.new [])
    dispose <- liftEffect $ createRoot \dispose -> do
      onSettled do
        Scope.perform (Scope.modifyRef (_ <> [ "settled" ]) log)
        Scope.release (Scope.cleanupRef (_ <> [ "settled cleanup" ]) log)
      liftSetup (logTo log "setup")
      pure dispose
    settle
    liftEffect dispose
    liftEffect (Ref.read log) >>= shouldEqual [ "setup", "settled", "settled cleanup" ]

  solidIt "rolls back partial acquisitions, even if a disposer throws" do
    log <- liftEffect (Ref.new [])
    result <- liftEffect $ Exception.try $ runManaged
      ( ( do
            Scope.release (Scope.cleanupRef (_ <> [ "first" ]) log)
            Scope.release (Unsafe.cleanup (Exception.throw "release failed"))
            Scope.release (Scope.cleanupRef (_ <> [ "last" ]) log)
            Scope.perform (Unsafe.sink (Exception.throw "acquisition failed"))
        ) :: Scope.Managed Unit
      )
    shouldEqual (isLeft result) true
    liftEffect (Ref.read log) >>= shouldEqual [ "last", "first" ]

  solidIt "cancels timers and loads and releases a stack just once" do
    log <- liftEffect (Ref.new [])
    let tick = void (Event.modifyRef (_ <> [ "late" ]) log)
    Cleanup dispose <- liftEffect $ runManaged
      ( ( do
            Scope.release (Scope.cleanupRef (_ <> [ "disposed" ]) log)
            Scope.timeout 5 tick
            Scope.interval 5 tick
            Scope.subscribe (Async.delay (Aff.Milliseconds 5.0)) (const tick)
        ) :: Scope.Settled Unit
      )
    liftEffect (dispose *> dispose)
    Aff.delay (Aff.Milliseconds 15.0)
    liftEffect (Ref.read log) >>= shouldEqual [ "disposed" ]

  solidIt "brackets a region and releases its subscriptions in LIFO order" do
    log <- liftEffect (Ref.new [])
    result <- Root.withRoot do
      owner <- Root.owner
      input /\ writer <- Root.signal 1
      doubled <- Root.runWithOwner owner (Root.memo ((_ * 2) <$> input))
      Root.watch doubled \n -> do
        Scope.release (Scope.cleanupRef (_ <> [ n ]) log)
        Scope.release (Scope.cleanupRef (_ <> [ negate n ]) log)
      Root.flush
      Root.write writer 3
      Root.flush
      Root.read doubled
    shouldEqual result 6
    liftEffect (Ref.read log) >>= shouldEqual [ -2, 2, -6, 6 ]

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
