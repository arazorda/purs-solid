module Test.Client.Store (spec) where

import Prelude

import Data.Maybe (Maybe(..))
import Data.Tuple.Nested ((/\))
import Effect.Aff (Milliseconds(..), delay, error, launchAff_, throwError, try)
import Effect.Aff.Class (liftAff)
import Effect.Class (liftEffect)
import Effect.Ref as Ref
import Solid.Action (action)
import Solid.Component (setup)
import Solid.Control as C
import Solid.DOM.HTML as H
import Solid.JSX (fragment, text)
import Solid.Reactivity (createEffect_)
import Solid.Setup (createRoot)
import Solid.Signal (createSignal, get)
import Solid.Signal as Signal
import Solid.Store (at, atIndex, createAsyncStore, createOptimisticStore, createProjection, createProjectionWith, createSelector, createSelectorBy, createStore, each, eachWhere, filter, focus, insertAt, items, modify, push, reconcile, reconcileRecord, removeAt, set, snapshot, swap, unshift, update, value)
import Test.Solid (catches, click, element, logged, mount, newLog, settle, shows, wait, write)
import Test.Spec (Spec, describe)
import Test.Spec.Assertions (shouldEqual)
import Web.DOM.Element (setAttribute)

data Status = Open | Done { by :: Maybe String }

derive instance Eq Status

describeStatus :: Status -> String
describeStatus = case _ of
  Open -> "open"
  Done { by: Just name } -> "done by " <> name
  Done _ -> "done"

spec :: Spec Unit
spec = describe "stores" do
  catches "a reader is notified about a field or row it doesn't read" do
    log <- newLog
    store /\ setStore <- liftEffect $ createStore { name: "a", rows: [ { id: 1, n: 1 }, { id: 2, n: 1 } ] }
    dispose <- liftEffect $ createRoot \dispose -> dispose <$ do
      createEffect_ (value (focus @"name" store)) \name -> write log name
      createEffect_ (value (focus @"rows" store)) \rows -> write log (show (_.n <$> rows))
    logged [ "a", "[1,1]" ] log
    update setStore $ at @"rows" $ eachWhere (\row -> row.id == 2) $ at @"n" $ modify (_ + 1)
    logged [ "[1,2]" ] log
    update setStore $ at @"name" $ set "b"
    logged [ "b" ] log
    liftEffect dispose

  catches "an update changes the record or snapshot that a caller holds" do
    let initial = { rows: [ { id: 1 } ] }
    store /\ setStore <- liftEffect $ createStore initial
    before <- liftEffect $ snapshot store
    update setStore $ at @"rows" (push { id: 2 }) <> at @"rows" (push { id: 3 })
    settle
    after <- liftEffect $ snapshot store
    [ initial, before, after ] `shouldEqual` [ { rows: [ { id: 1 } ] }, { rows: [ { id: 1 } ] }, { rows: [ { id: 1 }, { id: 2 }, { id: 3 } ] } ]

  catches "a data constructor comes back as a proxy, so matching on it fails" do
    store /\ setStore <- liftEffect $ createStore { status: Open, best: Nothing }
    update setStore $ at @"status" (set (Done { by: Just "ada" })) <> at @"best" (set (Just { score: 1 }))
    settle
    status <- liftEffect $ get $ value $ focus @"status" store
    best <- liftEffect $ get $ value $ focus @"best" store
    describeStatus status `shouldEqual` "done by ada"
    best `shouldEqual` Just { score: 1 }

  catches "filter or reconcile recreates the rows it keeps" do
    store /\ setStore <- liftEffect $ createStore { rows: [ { id: 1, name: "a" }, { id: 2, name: "b" }, { id: 3, name: "c" } ] }
    view <- mount $ H.ul {} [ C.forEach (items (focus @"rows" store)) \row -> H.li {} (value (focus @"name" row)) ]
    kept <- element "li:last-child" view
    liftEffect $ setAttribute "class" "kept" kept
    update setStore $ at @"rows" $ filter \row -> row.id /= 1
    shows """<ul><li>b</li><li class="kept">c</li></ul>""" view
    update setStore $ at @"rows" $ reconcile @"id" [ { id: 3, name: "C" }, { id: 4, name: "d" } ]
    shows """<ul><li class="kept">C</li><li>d</li></ul>""" view
    liftEffect view.dispose

  catches "createProjection notifies for the fields that stayed the same" do
    log <- newLog
    count /\ setCount <- liftEffect $ createSignal 1
    dispose <- liftEffect $ createRoot \dispose -> dispose <$ do
      store <- createProjection $ count <#> \n -> { n, isBig: n > 10 }
      createEffect_ (value (focus @"n" store)) (write log <<< show)
      createEffect_ (value (focus @"isBig" store)) (write log <<< show)
    logged [ "1", "false" ] log
    Signal.set setCount 2
    logged [ "2" ] log
    liftEffect dispose

  catches "createSelector notifies every row, or trips on __proto__" do
    log <- newLog
    selected /\ setSelected <- liftEffect $ createSignal "a"
    dispose <- liftEffect $ createRoot \dispose -> dispose <$ do
      isSelected <- createSelector selected
      createEffect_ (isSelected "a") \on -> write log ("a " <> show on)
      createEffect_ (isSelected "b") \on -> write log ("b " <> show on)
      createEffect_ (isSelected "__proto__") \on -> write log ("proto " <> show on)
    logged [ "a true", "b false", "proto false" ] log
    Signal.set setSelected "__proto__"
    logged [ "a false", "proto true" ] log
    liftEffect dispose

  catches "a failed action keeps its optimistic store update" do
    store /\ setStore <- liftEffect $ createOptimisticStore { rows: [ 1 ] }
    void $ try $ action do
      update setStore $ at @"rows" $ push 2
      liftAff $ delay (Milliseconds 1.0) *> throwError (error "rejected")
    settle
    liftEffect (snapshot store) >>= shouldEqual { rows: [ 1 ] }

  catches "an async store shows before it has loaded, or misses a value that a refresh changed" do
    runs <- liftEffect $ Ref.new 0
    view <- mount $ setup do
      loaded <- createAsyncStore $ pure do
        delay (Milliseconds 5.0)
        run <- liftEffect $ Ref.modify (_ + 1) runs
        pure { rows: [ { id: 1, run, status: if run == 1 then Open else Done { by: Just "ada" } } ] }
      let refresh = launchAff_ $ action $ liftAff (delay (Milliseconds 1.0)) *> liftEffect loaded.refresh
      pure $ H.p { onClick: \_ -> refresh } $ C.awaitStore (text "loading") loaded.store \store ->
        C.forEach (items (focus @"rows" store)) \row -> fragment
          [ text (show <$> value (focus @"run" row)), text (describeStatus <$> value (focus @"status" row)) ]
    shows "<p>loading</p>" view
    wait 10.0
    shows "<p>1open</p>" view
    click "p" view
    wait 20.0
    shows "<p>2done by ada</p>" view
    liftEffect view.dispose

  catches "store array/record combinators, Monoid mempty, reconcileRecord with changing id, or createSelectorBy fail" do
    store /\ setStore <- liftEffect $ createStore { rows: [ 1, 2, 3 ], meta: { id: 1, a: 1, b: 2 } }
    update setStore $ mempty
      <> at @"rows" (unshift 0 <> insertAt 2 9 <> atIndex 2 (set 10) <> removeAt 0 <> swap 0 1 <> each (modify (_ * 2)))
      <> at @"meta" (reconcileRecord { id: 2, a: 1, b: 9 })
    settle
    liftEffect (snapshot store) >>= shouldEqual { rows: [ 20, 2, 4, 6 ], meta: { id: 2, a: 1, b: 9 } }

    source /\ setSource <- liftEffect $ createSignal { list: [ { slug: "a", n: 1 }, { slug: "b", n: 2 } ] }
    proj /\ disposeProj <- liftEffect $ createRoot \d -> (_ /\ d) <$> createProjectionWith { key: "slug", name: "proj" } source
    Signal.set setSource { list: [ { slug: "b", n: 20 }, { slug: "a", n: 1 } ] }
    settle
    liftEffect (snapshot proj) >>= shouldEqual { list: [ { slug: "b", n: 20 }, { slug: "a", n: 1 } ] }
    liftEffect disposeProj

    selected /\ setSelected <- liftEffect $ createSignal Open
    log <- newLog
    dispose <- liftEffect $ createRoot \dispose -> dispose <$ do
      isSel <- createSelectorBy describeStatus selected
      createEffect_ (isSel Open) \on -> write log ("open " <> show on)
      createEffect_ (isSel (Done { by: Just "ada" })) \on -> write log ("ada " <> show on)
    logged [ "open true", "ada false" ] log
    Signal.set setSelected (Done { by: Just "ada" })
    logged [ "open false", "ada true" ] log
    liftEffect dispose
