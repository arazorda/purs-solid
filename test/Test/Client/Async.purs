module Test.Client.Async (spec) where

import Prelude

import Data.Either (isLeft)
import Data.Maybe (Maybe(..))
import Data.Tuple.Nested ((/\))
import Effect.Aff (Aff, Milliseconds(..), delay, error, launchAff_, throwError, try)
import Effect.Aff.Class (liftAff)
import Effect.Class (liftEffect)
import Effect.Ref as Ref
import Solid.Action (action)
import Solid.Async (createAsync, createAsyncWith, createAsyncWithInitial, createDeferred, createDeferredWith, isPending, resolve, serialized, until, untilJust, untilWith)
import Solid.Control as C
import Solid.DOM.HTML as H
import Solid.JSX (text)
import Solid.Reactivity (createEffect_)
import Solid.Setup (createRoot)
import Solid.Signal (createOptimistic, createOptimisticFrom, createSignal, get, set)
import Solid.Component (setup)
import Test.Solid (catches, click, logged, mount, newLog, settle, shows, wait, write)
import Test.Spec (Spec, describe)
import Test.Spec.Assertions (shouldEqual)

after :: forall a. Number -> a -> Aff a
after ms result = delay (Milliseconds ms) $> result

spec :: Spec Unit
spec = describe "async" do
  catches "a superseded request keeps running" do
    log <- newLog
    id /\ setId <- liftEffect $ createSignal 1
    dispose <- liftEffect $ createRoot \dispose -> dispose <$ do
      user /\ _ <- createAsync $ id <#> \n -> after 10.0 unit *> write log ("loaded " <> show n) $> n
      createEffect_ user (write log <<< show)
    settle
    set setId 2
    wait 30.0
    logged [ "loaded 2", "2" ] log
    set setId 3
    settle
    liftEffect dispose
    wait 30.0
    logged [] log

  catches "a failed load leaves resolve waiting, and a refresh doesn't run it again" do
    runs <- liftEffect $ Ref.new 0
    (value /\ refresh) /\ dispose <- liftEffect $ createRoot \dispose -> (_ /\ dispose) <$> createAsync
      ( pure do
          run <- liftEffect $ Ref.modify (_ + 1) runs
          if run == 1 then throwError (error "offline") else pure run
      )
    try (resolve value) >>= shouldEqual true <<< isLeft
    liftEffect refresh
    settle
    resolve value >>= shouldEqual 2
    liftEffect dispose

  catches "the screen falls back to loading during a reload, or doesn't say that it's pending" do
    id /\ setId <- liftEffect $ createSignal 1
    view <- mount $ setup do
      item /\ _ <- createAsync (id <#> after 10.0)
      pure $ C.await (text "loading") item \n -> H.p { class: { stale: isPending n } } (show <$> n)
    shows "loading" view
    wait 20.0
    shows "<p>1</p>" view
    set setId 2
    shows "<p class=\"stale\">1</p>" view
    wait 20.0
    shows "<p class=\"\">2</p>" view
    liftEffect view.dispose

  catches "a serialized value isn't decoded back to its type" do
    value /\ dispose <- liftEffect $ createRoot \dispose -> do
      value /\ _ <- createAsyncWith { ssr: serialized } $ pure $ pure { at: { x: 1 }, tags: [ "a" ] }
      pure (value /\ dispose)
    resolve value >>= shouldEqual { at: { x: 1 }, tags: [ "a" ] }
    liftEffect dispose

  catches "an action shows its real writes early, or its optimistic one late" do
    log <- newLog
    saved /\ setSaved <- liftEffect $ createSignal 1
    dispose /\ setDraft <- liftEffect $ createRoot \dispose -> do
      draft /\ setDraft <- createOptimisticFrom saved
      createEffect_ ({ draft: _, saved: _ } <$> draft <*> saved) (write log <<< show)
      pure (dispose /\ setDraft)
    logged [ "{ draft: 1, saved: 1 }" ] log
    result <- action do
      set setDraft 9
      set setSaved 5
      liftAff $ after 5.0 unit
      write log "server done"
      pure "result"
    result `shouldEqual` "result"
    logged [ "{ draft: 9, saved: 1 }", "server done", "{ draft: 5, saved: 5 }" ] log
    liftEffect dispose

  catches "a failed action keeps its optimistic write, or hides the error" do
    count /\ setCount <- liftEffect $ createOptimistic 1
    outcome <- try $ action do
      set setCount 2
      liftAff $ after 1.0 unit *> throwError (error "rejected")
    isLeft outcome `shouldEqual` true
    settle
    liftEffect (get count) >>= shouldEqual 1

  catches "an action started by an event handler doesn't update the view" do
    view <- mount $ setup do
      count /\ setCount <- createSignal 0
      let save = launchAff_ $ action $ liftAff (after 1.0 7) >>= set setCount
      pure $ H.button { onClick: \_ -> save } (show <$> count)
    click "button" view
    wait 5.0
    shows "<button>7</button>" view
    liftEffect view.dispose

  catches "createAsyncWithInitial, createDeferred, createDeferredWith, or untilWith misbehave" do
    ready /\ setReady <- liftEffect $ createSignal false
    never /\ _ <- liftEffect $ createSignal false
    found /\ setFound <- liftEffect $ createSignal (Nothing :: Maybe String)
    liftEffect $ launchAff_ $ after 5.0 unit *> set setReady true *> set setFound (Just "ok")
    until ready
    untilJust {} found >>= shouldEqual "ok"
    timedOut <- try (untilWith { timeout: 5 } never)
    isLeft timedOut `shouldEqual` true

    step /\ setStep <- liftEffect $ createSignal 1
    view <- mount $ setup do
      initial /\ _ <- createAsyncWithInitial {} "placeholder" (pure (after 10.0 "loaded"))
      deferred /\ _ <- createDeferred (pure (after 5.0 "deferred"))
      lagging /\ _ <- createDeferredWith { name: "lagging" } (step <#> \n -> after 10.0 ("v" <> show n))
      pure $ H.div {}
        [ H.span {} initial
        , C.await (text "...") deferred (H.b {})
        , C.await (text "lag-init") lagging \v -> H.i { class: { pending: isPending v } } v
        ]
    shows "<div><span>placeholder</span>...lag-init</div>" view
    wait 20.0
    shows "<div><span>loaded</span><b>deferred</b><i>v1</i></div>" view
    set setStep 2
    shows "<div><span>loaded</span><b>deferred</b><i class=\"pending\">v1</i></div>" view
    wait 20.0
    shows "<div><span>loaded</span><b>deferred</b><i class=\"\">v2</i></div>" view
    liftEffect view.dispose
