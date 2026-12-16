module Test.Core.Reactivity
  ( spec
  ) where

import Prelude

import Control.Promise (fromAff)
import Data.Array as Array
import Data.Foldable (for_)
import Effect.Exception as Exception
import Data.Either (isLeft)
import Data.Tuple.Nested ((/\))
import Effect.Aff as Aff
import Effect.Class (liftEffect)
import Effect.Exception (message)
import Effect.Ref as Ref
import Partial.Unsafe (unsafeCrashWith)
import Solid.Async as Async
import Solid.Internal.Setup (Owned(..))
import Solid.Internal.Scope (EventFor(..))
import Solid.Internal.Tracked (Memo(..))
import Solid.Owned as Owned
import Solid.Internal.Memo (createMemo, createWritableMemo, createWritableMemoWith)
import Solid.Reactivity (createEffect, createEffectWith, createEffect_, createReaction, createRenderEffect_, flush, track, withFlush)
import Solid.Scope as Scope
import Solid.Signal (Accessor, createSignal, createSignalWith, eqEquality, getCommitted, set)
import Solid.Unsafe (createRoot)
import Test.Solid (settle, solidIt, expectDiagnostic)
import Test.Spec (Spec, describe)
import Test.Spec.Assertions (shouldEqual)
import Unsafe.Reference (unsafeRefEq)

logTo :: Ref.Ref (Array String) -> String -> Scope.Sink Unit
logTo ref entry = Scope.modifyRef (_ <> [ entry ]) ref

spec :: Spec Unit
spec = describe "Solid.Reactivity" do
  solidIt "rejects a memo read after disposal even through an escaped foreign callback" do
    parts <- liftEffect $ createRoot \dispose -> do
      memo <- createMemo (pure 1 :: Accessor Int)
      pure { memo, dispose }
    liftEffect parts.dispose
    result <- liftEffect (Exception.try (getCommitted parts.memo))
    isLeft result `shouldEqual` true

  solidIt "guards both sides of a scoped signal if foreign code retains the callbacks" do
    let Owned setup = Owned.signal 1
    parts <- liftEffect $ createRoot \dispose -> do
      state <- setup
      let
        Memo read = state.value
        Event write = state.set 2
      pure { read, write, dispose }
    liftEffect parts.write
    liftEffect flush
    liftEffect (getCommitted parts.read) >>= flip shouldEqual 2
    liftEffect parts.dispose
    liftEffect (Exception.try (getCommitted parts.read)) >>= isLeft >>> shouldEqual true
    liftEffect (Exception.try parts.write) >>= isLeft >>> shouldEqual true

  solidIt "refuses escaped async reads and reaction tracking after disposal" do
    parts <- liftEffect $ createRoot \dispose -> do
      source /\ _ <- Async.createAsync (pure (pure 1))
      reaction <- createReaction (pure unit)
      pure { source, reaction, dispose }
    liftEffect parts.dispose
    liftEffect (Exception.try (track parts.reaction (pure 1 :: Accessor Int))) >>= isLeft >>> shouldEqual true
    Aff.try (Async.resolve parts.source) >>= isLeft >>> shouldEqual true

  solidIt "reports a sustained burst of effect applications in development" do
    expectDiagnostic "purs-solid:rapid-effect" do
      liftEffect do
        source /\ setter <- createSignal 0
        dispose <- createRoot \dispose -> do
          createEffect_ source (const (pure unit))
          pure dispose
        for_ (Array.range 1 110) \n -> withFlush (set setter n)
        dispose

  describe "createMemo" do
    solidIt "a synchronous memo preserves a promise as data" do
      promise <- liftEffect (fromAff (pure 7))
      result <- liftEffect $ createRoot \_ -> do
        source /\ _ <- createSignal promise
        createMemo source
      actual <- liftEffect (getCommitted result)
      shouldEqual (unsafeRefEq promise actual) true
      settled <- Async.resolve result
      shouldEqual (unsafeRefEq promise settled) true
      source /\ reload <- liftEffect $ createRoot \_ -> Async.createAsync (pure (pure promise))
      loaded <- Async.resolve source
      refreshed <- Async.refreshAff reload
      shouldEqual (unsafeRefEq promise loaded && unsafeRefEq promise refreshed) true

    solidIt "notifies only when its result changes" do
      log <- liftEffect (Ref.new [])
      setSource <- liftEffect $ createRoot \_ -> do
        source /\ setSource <- createSignal 1
        bucket <- createMemo ((_ `div` 10) <$> source)
        createEffect_ bucket \b -> logTo log (show b)
        pure setSource
      settle
      liftEffect (set setSource 5)
      settle
      liftEffect (set setSource 12)
      settle
      liftEffect (Ref.read log) >>= shouldEqual [ "0", "1" ]

    solidIt "tracks dependencies dynamically through bind" do
      log <- liftEffect (Ref.new [])
      setters <- liftEffect $ createRoot \_ -> do
        useLeft /\ setUseLeft <- createSignal true
        left /\ setLeft <- createSignal "L1"
        right /\ setRight <- createSignal "R1"
        chosen <- createMemo do
          flag <- useLeft
          if flag then left else right
        createEffect_ chosen (logTo log)
        pure { setUseLeft, setLeft, setRight }
      settle
      -- `right` isn't a dependency while `useLeft` is true.
      liftEffect (set setters.setRight "R2")
      settle
      liftEffect (set setters.setUseLeft false)
      settle
      liftEffect (set setters.setLeft "L2")
      settle
      liftEffect (Ref.read log) >>= shouldEqual [ "L1", "R2" ]

  describe "createWritableMemo" do
    solidIt "a write wins until a dependency changes" do
      result <- liftEffect do
        parts <- createRoot \_ -> do
          source /\ setSource <- createSignal 5
          derived /\ setDerived <- createWritableMemo ((_ * 10) <$> source)
          pure { derived, setSource, setDerived }
        initial <- withFlush (getCommitted parts.derived)
        withFlush (set parts.setDerived 99)
        written <- getCommitted parts.derived
        withFlush (set parts.setSource 6)
        rederived <- getCommitted parts.derived
        pure [ initial, written, rederived ]
      result `shouldEqual` [ 50, 99, 60 ]

    solidIt "derives from an Async source and resets when the source changes" do
      parts <- liftEffect $ createRoot \_ -> do
        group /\ setGroup <- createSignal "a"
        items /\ _ <- Async.createAsync (group <#> \g -> Async.delay (Aff.Milliseconds 5.0) $> [ g <> "1", g <> "2" ])
        selected /\ setSelected <- createWritableMemo (Array.head <$> items)
        pure { selected, setGroup, setSelected }
      first <- Async.resolve parts.selected
      liftEffect (withFlush (set parts.setSelected (Array.head [ "a2" ])))
      picked <- Async.resolve parts.selected
      liftEffect (withFlush (set parts.setGroup "b"))
      reset <- Async.resolve parts.selected
      [ first, picked, reset ] `shouldEqual` [ Array.head [ "a1" ], Array.head [ "a2" ], Array.head [ "b1" ] ]

  describe "createEffect" do
    solidIt "runs cleanups before the next apply and on dispose" do
      log <- liftEffect (Ref.new [])
      parts <- liftEffect $ createRoot \dispose -> do
        value /\ setValue <- createSignal 0
        createEffect value \v -> do
          Scope.perform (logTo log ("apply " <> show v))
          Scope.release (Scope.cleanupRef (_ <> [ "cleanup " <> show v ]) log)
        pure { setValue, dispose }
      settle
      liftEffect (set parts.setValue 1)
      settle
      liftEffect parts.dispose
      liftEffect (Ref.read log) >>= shouldEqual [ "apply 0", "cleanup 0", "apply 1", "cleanup 1" ]

    solidIt "defer skips the initial apply" do
      log <- liftEffect (Ref.new [])
      setValue <- liftEffect $ createRoot \_ -> do
        value /\ setValue <- createSignal 0
        createEffectWith { defer: true } value \v -> do
          Scope.perform (logTo log (show v))
        pure setValue
      settle
      liftEffect (set setValue 1)
      settle
      liftEffect (Ref.read log) >>= shouldEqual [ "1" ]

    solidIt "onError receives compute-phase errors" do
      log <- liftEffect (Ref.new [])
      setValue <- liftEffect $ createRoot \_ -> do
        value /\ setValue <- createSignal 0
        let checked = value <#> \v -> if v > 0 then unsafeCrashWith "boom" else v
        createEffectWith { onError: logTo log <<< message } checked \v -> do
          Scope.perform (logTo log ("apply " <> show v))
          pure unit
        pure setValue
      settle
      liftEffect (set setValue 1)
      settle
      entries <- liftEffect (Ref.read log)
      Array.take 1 entries `shouldEqual` [ "apply 0" ]
      Array.length entries `shouldEqual` 2

    solidIt "createRenderEffect applies synchronously during the flush" do
      log <- liftEffect (Ref.new [])
      setValue <- liftEffect $ createRoot \_ -> do
        value /\ setValue <- createSignal "a"
        createRenderEffect_ value (logTo log)
        pure setValue
      liftEffect do
        withFlush (set setValue "b")
      liftEffect (Ref.read log) >>= shouldEqual [ "a", "b" ]

  describe "createReaction" do
    solidIt "fires once after a tracked change" do
      fired <- liftEffect (Ref.new 0)
      parts <- liftEffect $ createRoot \_ -> do
        value /\ setValue <- createSignal 0
        reaction <- createReaction (Scope.modifyRef (_ + 1) fired)
        pure { value, setValue, reaction }
      liftEffect (track parts.reaction parts.value)
      liftEffect (set parts.setValue 1)
      settle
      liftEffect (set parts.setValue 2)
      settle
      liftEffect (Ref.read fired) >>= shouldEqual 1

  solidIt "flush applies pending writes immediately" do
    result <- liftEffect do
      value /\ setValue <- createSignal "old"
      set setValue "new"
      flush
      getCommitted value
    result `shouldEqual` "new"

  solidIt "unobserved runs when a signal loses its last reader" do
    calls <- liftEffect (Ref.new 0)
    dispose <- liftEffect $ createRoot \disposeRoot -> do
      value /\ _ <- createSignalWith { unobserved: Scope.modifyRef (_ + 1) calls } 1
      createEffect_ value \_ -> pure unit
      pure disposeRoot
    settle
    liftEffect dispose
    settle
    liftEffect (Ref.read calls) >>= shouldEqual 1

  solidIt "createWritableMemoWith takes an equality" do
    runs <- liftEffect (Ref.new 0)
    setValue <- liftEffect $ createRoot \_ -> do
      source /\ setSource <- createSignal { n: 1 }
      derived /\ _ <- createWritableMemoWith { equals: eqEquality } source
      createEffect_ derived \_ -> Scope.modifyRef (_ + 1) runs
      pure setSource
    settle
    liftEffect (set setValue { n: 1 })
    settle
    liftEffect (Ref.read runs) >>= shouldEqual 1

  solidIt "createWritableMemoWith lazy allows set before first read" do
    result <- liftEffect do
      parts <- createRoot \_ -> do
        source /\ _ <- createSignal 1
        memo /\ setter <- createWritableMemoWith { lazy: true } source
        pure { memo, setter }
      withFlush (set parts.setter 9)
      getCommitted parts.memo
    result `shouldEqual` 9
