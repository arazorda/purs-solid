module Test.Client.Reactivity (spec) where

import Prelude

import Data.Either (isLeft)
import Data.Maybe (Maybe(..))
import Data.Tuple.Nested ((/\))
import Effect.Aff (Milliseconds(..), delay, try)
import Effect.Aff.Class (liftAff)
import Effect.Class (liftEffect)
import Effect.Exception (message)
import Effect.Exception.Unsafe (unsafeThrow)
import Solid.Action (action)
import Solid.Component (setup)
import Solid.Context (createContext, createRequiredContext, provide, useContext)
import Solid.JSX (text)
import Solid.Reactivity (createEffect, createEffectWith, createEffect_, createMemo, createReaction, createRenderEffectWith, createRenderEffect_, createWritableMemo, createWritableMemoWith, track)
import Solid.Setup (createRoot, getOwner, isDisposed, liftSetup, onCleanup, onFlush, onSettled, onSettledEffect, onSettled_, runWithOwner)
import Solid.Signal (alwaysNotify, createSignal, createSignalWith, eqEquality, get, modify, set, untrack)
import Test.Solid (catches, logged, mount, newLog, reports, settle, shows, write)
import Test.Spec (Spec, describe, it)
import Test.Spec.Assertions (shouldEqual)

spec :: Spec Unit
spec = describe "reactivity" do
  catches "a function in a signal is called instead of stored" do
    f /\ setF <- liftEffect $ createSignal (_ + 1)
    value <- liftEffect $ get f
    value 1 `shouldEqual` 2
    set setF (_ * 10)
    settle
    next <- liftEffect $ get f
    next 1 `shouldEqual` 10

  catches "modify misses a write that is still pending" do
    count /\ setCount <- liftEffect $ createSignal 1
    modify setCount (_ + 1)
    modify setCount (_ * 10)
    settle
    liftEffect (get count) >>= shouldEqual 20

  catches "a signal's equality option is ignored" do
    log <- newLog
    byEq /\ setByEq <- liftEffect $ createSignalWith { equals: eqEquality } { id: 1 }
    always /\ setAlways <- liftEffect $ createSignalWith { equals: alwaysNotify } 1
    dispose <- liftEffect $ createRoot \dispose -> dispose <$ do
      createEffect_ byEq \_ -> write log "eq"
      createEffect_ always \_ -> write log "always"
    logged [ "eq", "always" ] log
    set setByEq { id: 1 }
    set setAlways 1
    logged [ "always" ] log
    liftEffect dispose

  catches "a memo notifies when its result is the same" do
    log <- newLog
    count /\ setCount <- liftEffect $ createSignal 1
    dispose <- liftEffect $ createRoot \dispose -> dispose <$ do
      isBig <- createMemo (count <#> (_ > 10))
      createEffect_ isBig (write log <<< show)
    set setCount 2
    set setCount 3
    logged [ "false" ] log
    set setCount 11
    logged [ "true" ] log
    liftEffect dispose

  catches "bind keeps the dependency of a branch it left, or tracks an untracked read" do
    log <- newLog
    useFirst /\ setUseFirst <- liftEffect $ createSignal true
    first /\ setFirst <- liftEffect $ createSignal "a"
    second /\ setSecond <- liftEffect $ createSignal "b"
    quiet /\ setQuiet <- liftEffect $ createSignal "q"
    dispose <- liftEffect $ createRoot \dispose -> dispose <$ do
      let picked = useFirst >>= if _ then first else second
      createEffect_ (append <$> picked <*> untrack quiet) (write log)
    logged [ "aq" ] log
    set setSecond "B"
    set setQuiet "Q"
    logged [] log
    set setUseFirst false
    logged [ "BQ" ] log
    set setFirst "A"
    logged [] log
    liftEffect dispose

  catches "a write to a writable memo is lost, or outlives a source change" do
    source /\ setSource <- liftEffect $ createSignal 1
    dispose /\ value /\ setValue <- liftEffect $ createRoot \dispose -> (dispose /\ _) <$> createWritableMemo source
    set setValue 50
    settle
    liftEffect (get value) >>= shouldEqual 50
    set setSource 2
    settle
    liftEffect (get value) >>= shouldEqual 2
    liftEffect dispose

  catches "an effect's cleanup is skipped or runs after the next apply" do
    log <- newLog
    count /\ setCount <- liftEffect $ createSignal 1
    dispose <- liftEffect $ createRoot \dispose -> dispose <$ createEffect count \n ->
      write log ("apply " <> show n) $> write log ("clean " <> show n)
    settle
    set setCount 2
    logged [ "apply 1", "clean 1", "apply 2" ] log
    liftEffect dispose
    logged [ "clean 2" ] log

  catches "the defer and onError options are ignored" do
    log <- newLog
    count /\ setCount <- liftEffect $ createSignal 1
    dispose <- liftEffect $ createRoot \dispose -> dispose <$ do
      let compute = count <#> \n -> if n == 3 then unsafeThrow "boom" else n
      createEffectWith { defer: true, onError: write log <<< message } compute \n -> write log (show n) $> pure unit
    logged [] log
    set setCount 2
    logged [ "2" ] log
    set setCount 3
    logged [ "boom" ] log
    liftEffect dispose

  catches "setup callbacks run in the wrong order or never" do
    log <- newLog
    dispose <- liftEffect $ createRoot \dispose -> dispose <$ do
      onCleanup $ write log "first"
      onCleanup $ write log "second"
      onSettled $ write log "settled" $> write log "unsettled"
      liftSetup $ write log "body"
    logged [ "body", "settled" ] log
    liftEffect dispose
    logged [ "unsettled", "second", "first" ] log

  catches "a computation made with runWithOwner outlives its owner" do
    log <- newLog
    count /\ setCount <- liftEffect $ createSignal 1
    owner /\ dispose <- liftEffect $ createRoot \dispose -> (_ /\ dispose) <$> getOwner
    liftEffect $ runWithOwner owner $ createEffect_ count (write log <<< show)
    logged [ "1" ] log
    liftEffect dispose
    set setCount 2
    logged [] log

  it "a signal write in setup is not reported" do
    _ /\ setCount <- liftEffect $ createSignal 0
    reports "REACTIVE_WRITE_IN_OWNED_SCOPE" $ liftEffect $ createRoot \_ -> liftSetup $ set setCount 1

  catches "useContext misses the nearest provider, or reads unit as missing" do
    let
      name = createContext "default"
      nothing = createContext (Just unit)
      unitContext = createContext unit
      view = setup do
        value <- useContext name
        missing <- useContext nothing
        isUnit <- useContext unitContext
        pure $ text (value <> show missing <> show isUnit)
    mounted <- mount $ provide name "outer" $ provide name "inner" $ provide nothing Nothing view
    shows "innerNothingunit" mounted
    outside <- mount view
    shows "default(Just unit)unit" outside
    liftEffect (mounted.dispose *> outside.dispose)

  catches "createRequiredContext, isDisposed, onSettled_, onFlush, createRenderEffectWith, or createReaction fail" do
    log <- newLog
    let required = createRequiredContext "req"
    provided <- mount $ provide required "present" $ setup $ text <$> useContext required
    shows "present" provided
    liftEffect provided.dispose
    missingOutcome <- try $ mount $ setup $ text <$> useContext required
    isLeft missingOutcome `shouldEqual` true

    count /\ setCount <- liftEffect $ createSignal 1
    owner /\ dispose <- liftEffect $ createRoot \dispose -> do
      o <- getOwner
      onSettled_ $ write log "settled_"
      createRenderEffect_ count \n -> write log ("render " <> show n)
      createRenderEffectWith { defer: true } count \n -> write log ("defer " <> show n) $> pure unit
      wm /\ setWm <- createWritableMemoWith { equals: eqEquality, ownedWrite: true } (count <#> \n -> { n })
      createEffect_ wm \r -> write log ("wm " <> show r.n)
      reaction <- createReaction (write log "reacted")
      track reaction (void count)
      liftSetup $ set setWm { n: 1 }
      pure (o /\ dispose)
    liftEffect (isDisposed owner) >>= shouldEqual false
    logged [ "render 1", "wm 1", "settled_" ] log
    liftEffect do
      onFlush (write log "flushed")
      set setCount 2
    logged [ "render 2", "defer 2", "reacted", "wm 2", "flushed" ] log
    liftEffect dispose
    liftEffect (isDisposed owner) >>= shouldEqual true

    void $ action do
      liftAff (delay (Milliseconds 2.0))
      liftEffect $ onSettledEffect (write log "after-action")
    logged [ "after-action" ] log
