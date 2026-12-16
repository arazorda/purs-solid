module Test.Core.Action
  ( spec
  ) where

import Prelude

import Data.Either (isLeft)
import Data.Tuple.Nested ((/\))
import Effect.Aff (Milliseconds(..), delay, forkAff, joinFiber, throwError, try)
import Effect.Class (liftEffect)
import Effect.Exception (error)
import Effect.Ref as Ref
import Solid.Action (action, createOptimistic, createOptimisticFrom, setOptimistic)
import Solid.Action as Action
import Solid.Async as Async
import Solid.Async (createAsync, isPending, resolve)
import Solid.Internal.Memo (createMemo)
import Solid.Reactivity (createEffect_, flush)
import Solid.Scope as Scope
import Solid.Signal (createSignal, getCommitted)
import Solid.Signal as Signal
import Solid.Store (createOptimisticStore, createStore, focus, key, value)
import Solid.Store as Store
import Solid.Unsafe (createRoot, load)
import Test.Solid (solidIt)
import Test.Spec (Spec, describe)
import Test.Spec.Assertions (shouldEqual)

spec :: Spec Unit
spec = describe "Solid.Action" do
  solidIt "runs its steps and completes with the result" do
    total /\ setTotal <- liftEffect (createSignal 0)
    let
      addLater = action \n -> do
        x <- Action.await (Async.delay (Milliseconds 5.0) $> n)
        Signal.set setTotal x
        pure (x * 2)
    result <- addLater 21
    liftEffect flush
    committed <- liftEffect (getCommitted total)
    { result, committed } `shouldEqual` { result: 42, committed: 21 }

  solidIt "optimistic values show during the action; real writes commit at the end" do
    parts <- liftEffect $ createRoot \_ -> do
      saved /\ setSaved <- createSignal "old"
      saving /\ setSaving <- createOptimistic false
      createEffect_ (Tuple' <$> saved <*> saving) \_ -> pure unit
      pure { saved, setSaved, saving, setSaving }
    let
      save = action \next -> do
        setOptimistic parts.setSaving true
        Signal.set parts.setSaved next
        Action.await (Async.delay (Milliseconds 20.0))
    running <- forkAff (save "new")
    delay (Milliseconds 5.0)
    liftEffect flush
    during <- liftEffect ({ saving: _, saved: _ } <$> getCommitted parts.saving <*> getCommitted parts.saved)
    joinFiber running
    liftEffect flush
    after <- liftEffect ({ saving: _, saved: _ } <$> getCommitted parts.saving <*> getCommitted parts.saved)
    during `shouldEqual` { saving: true, saved: "old" }
    after `shouldEqual` { saving: false, saved: "new" }

  solidIt "a failing action rejects and its optimistic writes revert" do
    parts <- liftEffect $ createRoot \_ -> do
      saving /\ setSaving <- createOptimistic false
      createEffect_ saving \_ -> pure unit
      pure { saving, setSaving }
    let
      save = action \_ -> do
        setOptimistic parts.setSaving true
        Action.await (Async.delay (Milliseconds 5.0))
        Action.await (load (throwError (error "offline"))) :: _ Unit
    result <- try (save unit)
    liftEffect flush
    after <- liftEffect (getCommitted parts.saving)
    { failed: isLeft result, after } `shouldEqual` { failed: true, after: false }

  solidIt "createOptimisticFrom follows its source once the action settles" do
    parts <- liftEffect $ createRoot \_ -> do
      count /\ setCount <- createSignal 1
      shown /\ setShown <- createOptimisticFrom count
      createEffect_ shown \_ -> pure unit
      pure { shown, setCount, setShown }
    let
      increment = action \_ -> do
        setOptimistic parts.setShown 2
        Action.await (Async.delay (Milliseconds 10.0))
        Signal.set parts.setCount 2
    running <- forkAff (increment unit)
    delay (Milliseconds 3.0)
    liftEffect flush
    during <- liftEffect (getCommitted parts.shown)
    joinFiber running
    liftEffect flush
    after <- liftEffect (getCommitted parts.shown)
    { during, after } `shouldEqual` { during: 2, after: 2 }

  solidIt "optimistic store updates show during the action only" do
    parts <- liftEffect $ createRoot \_ -> do
      saved /\ setSaved <- createStore { items: [ "a" ] }
      pending /\ setPending <- createOptimisticStore { items: [] :: Array String }
      createEffect_ (Tuple' <$> value saved <*> value pending) \_ -> pure unit
      pure { saved, setSaved, pending, setPending }
    let
      add = action \item -> do
        Store.updateOptimistic parts.setPending (Store.at (key @"items") (Store.push item))
        Action.await (Async.delay (Milliseconds 10.0))
        Store.update parts.setSaved (Store.at (key @"items") (Store.push item))
    running <- forkAff (add "b")
    delay (Milliseconds 3.0)
    liftEffect flush
    during <- liftEffect (getCommitted (value (focus (key @"items") parts.pending)))
    joinFiber running
    liftEffect flush
    afterPending <- liftEffect (getCommitted (value (focus (key @"items") parts.pending)))
    afterSaved <- liftEffect (getCommitted (value (focus (key @"items") parts.saved)))
    { during, afterPending, afterSaved } `shouldEqual` { during: [ "b" ], afterPending: [], afterSaved: [ "a", "b" ] }

  solidIt "affects marks an async value pending while the action runs" do
    parts <- liftEffect $ createRoot \_ -> do
      user /\ refreshUser <- createAsync (pure (Async.delay (Milliseconds 5.0) $> "ada"))
      pending <- createMemo (isPending user)
      createEffect_ pending \_ -> pure unit
      pure { user, refreshUser, pending }
    _ <- resolve parts.user
    let
      reload = action \_ -> do
        Action.affects parts.refreshUser
        Action.await (Async.delay (Milliseconds 20.0))
    running <- forkAff (reload unit)
    delay (Milliseconds 5.0)
    liftEffect flush
    during <- liftEffect (getCommitted parts.pending)
    joinFiber running
    liftEffect flush
    after <- liftEffect (getCommitted parts.pending)
    { during, after } `shouldEqual` { during: true, after: false }

  solidIt "Store.affects marks part of a store pending while the action runs" do
    parts <- liftEffect $ createRoot \_ -> do
      state /\ _ <- createStore { profile: { name: "ada" } }
      let profile = focus (key @"profile") state
      pending <- createMemo (isPending (value profile))
      createEffect_ pending \_ -> pure unit
      pure { profile, pending }
    let
      save = action \_ -> do
        Store.affects parts.profile
        Action.await (Async.delay (Milliseconds 20.0))
    running <- forkAff (save unit)
    delay (Milliseconds 5.0)
    liftEffect flush
    during <- liftEffect (getCommitted parts.pending)
    joinFiber running
    liftEffect flush
    after <- liftEffect (getCommitted parts.pending)
    { during, after } `shouldEqual` { during: true, after: false }

  solidIt "createOptimisticProjectionAsync overlays optimistic writes and reverts on failure" do
    saved <- liftEffect (Ref.new [ { id: 1, done: false } ])
    failNext <- liftEffect (Ref.new true)
    parts <- liftEffect $ createRoot \_ -> do
      todos <- Store.createOptimisticProjectionAsync
        ( pure do
            Async.delay (Milliseconds 5.0)
            list <- Async.perform (Scope.readRef saved)
            pure (Store.set list)
        )
        []
      createEffect_ (value todos.store) \_ -> pure unit
      pure todos
    initial <- resolve (value parts.store)
    let
      toggle = action \id -> do
        Store.updateOptimistic parts.setter $
          Store.eachWhere (\t -> t.id == id) (Store.atKey @"done" (Store.modify not))
        Action.await do
          Async.delay (Milliseconds 15.0)
          shouldFail <- Async.perform (Scope.readRef failNext)
          if shouldFail then do
            Async.perform (Scope.writeRef false failNext)
            Async.fail (error "rejected")
          else
            Async.perform (Scope.modifyRef (map (\t -> if t.id == id then t { done = not t.done } else t)) saved)
        Async.refresh parts.refresh
    failedFiber <- forkAff (try (toggle 1))
    delay (Milliseconds 5.0)
    liftEffect flush
    duringFail <- resolve (value parts.store)
    failedOutcome <- joinFiber failedFiber
    liftEffect flush
    afterFail <- resolve (value parts.store)
    okFiber <- forkAff (toggle 1)
    delay (Milliseconds 5.0)
    liftEffect flush
    duringOk <- resolve (value parts.store)
    joinFiber okFiber
    delay (Milliseconds 15.0)
    liftEffect flush
    afterOk <- resolve (value parts.store)
    { initial, duringFail, failed: isLeft failedOutcome, afterFail, duringOk, afterOk } `shouldEqual`
      { initial: [ { id: 1, done: false } ]
      , duringFail: [ { id: 1, done: true } ]
      , failed: true
      , afterFail: [ { id: 1, done: false } ]
      , duringOk: [ { id: 1, done: true } ]
      , afterOk: [ { id: 1, done: true } ]
      }

data Tuple' a b = Tuple' a b
