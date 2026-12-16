module Test.Core.Store
  ( spec
  ) where

import Prelude

import Data.Array as Array
import Data.Either (Either(..))
import Data.Maybe (Maybe(..))
import Partial.Unsafe (unsafeCrashWith)
import Data.Traversable (sequence, traverse)
import Data.Tuple.Nested ((/\))
import Effect.Aff (Milliseconds(..), delay)
import Effect.Class (liftEffect)
import Effect.Ref as Ref
import Solid.Async as Async
import Solid.Async (refreshAff, resolve)
import Solid.Component as Component
import Solid.Control as Control
import Solid.DOM.HTML as H
import Solid.JSX (text)
import Solid.Reactivity (createEffect_, flush, withFlush)
import Solid.Scope as Scope
import Solid.Signal (createSignal, getCommitted)
import Solid.Signal as Signal
import Solid.Store (createStore, focus, key, value)
import Solid.Store as Store
import Solid.Collection as Collection
import Solid.Internal.Revision (Revision(..))
import Solid.KeyedArray as Keyed
import Solid.Unsafe (createRoot, liftSetup, sample)
import Solid.Unsafe as Unsafe
import Solid.Utility (mapArray)
import Test.Solid (keyed, mountFirstText, settle, solidIt, waitForHtml)
import Test.Spec (Spec, describe)
import Test.Spec.Assertions (shouldEqual)

data Status = Active | Archived { reason :: String }

newtype WrappedRecord = WrappedRecord { name :: String }

derive newtype instance Eq WrappedRecord

derive instance Eq Status

instance Show Status where
  show = case _ of
    Active -> "Active"
    Archived r -> "(Archived " <> show r <> ")"

type Todo = { id :: Int, title :: String, done :: Boolean }

todo :: Int -> String -> Todo
todo id title = { id, title, done: false }

logTo :: Ref.Ref (Array String) -> String -> Scope.Sink Unit
logTo ref entry = Scope.modifyRef (_ <> [ entry ]) ref

spec :: Spec Unit
spec = describe "Solid.Store" do
  solidIt "composes local patches and rejects stale, skipped or recycled identities in one batch" do
    let initial = keyed [ todo 1 "first", todo 2 "second" ]
    result <- liftEffect do
      local <- Store.collection @"id" initial
      Store.patch local 1 { title: "changed" }
      Store.patch local 1 { done: true }
      remote <- Store.versionedCollection (Collection.snapshot (Revision 1) initial)
      let replace base next xs = Store.applyChanges remote (Store.changes (Revision base) (Collection.snapshot (Revision next) xs))
      outcomes <- sequence
        [ replace 1 2 (Keyed.remove 1 initial)
        , replace 1 3 initial
        , replace 3 4 initial
        , replace 2 3 initial
        ]
      flush
      version <- getCommitted (Store.revision remote)
      edited <- Keyed.toArray <$> getCommitted (Store.rows local)
      pure { outcomes, version, edited }
    shouldEqual result
      { outcomes: [ Store.Applied, Store.Stale, Store.Conflict, Store.Conflict ]
      , version: Revision 2
      , edited: [ { id: 1, title: "changed", done: true }, todo 2 "second" ]
      }

  solidIt "reads and writes through typed paths" do
    result <- liftEffect do
      state /\ setState <- createStore { user: { name: "ada", age: 36 } }
      let name = value (focus (key @"user" >>> key @"name") state)
      before <- getCommitted name
      withFlush $ Store.update setState $ Store.at (key @"user" >>> key @"name") (Store.set "grace")
      after <- getCommitted name
      pure { before, after }
    result `shouldEqual` { before: "ada", after: "grace" }

  solidIt "only readers of the changed part are notified" do
    log <- liftEffect (Ref.new [])
    setState <- liftEffect $ createRoot \_ -> do
      state /\ setState <- createStore { a: 1, b: 1 }
      createEffect_ (value (focus (key @"a") state)) \a -> logTo log ("a=" <> show a)
      pure setState
    settle
    liftEffect $ Store.update setState $ Store.at (key @"b") (Store.modify (_ + 1))
    settle
    liftEffect $ Store.update setState $ Store.at (key @"a") (Store.modify (_ + 1))
    settle
    liftEffect (Ref.read log) >>= shouldEqual [ "a=1", "a=2" ]

  solidIt "array updates: push, eachWhere, atIndex, filter" do
    result <- liftEffect do
      state /\ setState <- createStore { todos: [ todo 1 "a", todo 2 "b" ] }
      let
        todos = Store.at (key @"todos")
        toggle id = todos $ Store.eachWhere (\t -> t.id == id) $ Store.at (key @"done") (Store.modify not)
      withFlush $ Store.update setState $
        todos (Store.push (todo 3 "c"))
          <> toggle 2
          <> todos (Store.atIndex 0 (Store.at (key @"title") (Store.set "A")))
          <> todos (Store.atIndex 99 (Store.at (key @"title") (Store.set "ignored")))
      afterEdits <- getCommitted (value (focus (key @"todos") state))
      withFlush $ Store.update setState $ todos (Store.filter (not <<< _.done))
      afterFilter <- getCommitted (value (focus (key @"todos") state))
      pure { afterEdits, afterFilter }
    result.afterEdits `shouldEqual` [ { id: 1, title: "A", done: false }, { id: 2, title: "b", done: true }, todo 3 "c" ]
    result.afterFilter `shouldEqual` [ { id: 1, title: "A", done: false }, todo 3 "c" ]

  solidIt "ADTs stay atomic: pattern matching works after a round trip" do
    result <- liftEffect do
      state /\ setState <- createStore
        { selected: Nothing :: Maybe Todo
        , statuses: [ Active ]
        }
      withFlush $ Store.update setState $
        Store.at (key @"selected") (Store.set (Just (todo 1 "a")))
          <> Store.at (key @"statuses") (Store.push (Archived { reason: "old" }))
      selected <- getCommitted (value (focus (key @"selected") state))
      statuses <- getCommitted (value (focus (key @"statuses") state))
      let
        selectedTitle = case selected of
          Just t -> t.title
          Nothing -> "none"
        archivedReasons = statuses # Array.mapMaybe case _ of
          Archived r -> Just r.reason
          Active -> Nothing
      pure { selectedTitle, archivedReasons, firstIsActive: Array.head statuses == Just Active }
    result `shouldEqual` { selectedTitle: "a", archivedReasons: [ "old" ], firstIsActive: true }

  solidIt "item cursors keep identity, so keyed mapping reuses rows" do
    calls <- liftEffect (Ref.new 0)
    result <- liftEffect do
      parts <- createRoot \_ -> do
        state /\ setState <- createStore { todos: [ todo 1 "a", todo 2 "b" ] }
        rows <- mapArray (Store.items (focus (key @"todos") state)) \row _ -> do
          liftSetup (Ref.modify_ (_ + 1) calls)
          pure (value (focus (key @"title") row))
        pure { rows, setState }
      _ <- getCommitted parts.rows
      withFlush $ Store.update parts.setState $ Store.at (key @"todos") (Store.push (todo 3 "c"))
      rows <- getCommitted parts.rows
      traverseGet rows
    result `shouldEqual` [ "a", "b", "c" ]
    liftEffect (Ref.read calls) >>= shouldEqual 3

  solidIt "a row's readers ignore changes to other rows" do
    log <- liftEffect (Ref.new [])
    setState <- liftEffect $ createRoot \_ -> do
      state /\ setState <- createStore { todos: [ todo 1 "a", todo 2 "b" ] }
      rows <- sample (Store.items (focus (key @"todos") state))
      case Array.head rows of
        Just first -> createEffect_ (value (focus (key @"title") first)) (logTo log)
        Nothing -> pure unit
      pure setState
    settle
    liftEffect $ Store.update setState $ Store.at (key @"todos") $ Store.atIndex 1 $ Store.at (key @"title") (Store.set "B")
    settle
    liftEffect $ Store.update setState $ Store.at (key @"todos") $ Store.atIndex 0 $ Store.at (key @"title") (Store.set "A")
    settle
    liftEffect (Ref.read log) >>= shouldEqual [ "a", "A" ]

  solidIt "reconcileBy keeps observed rows when elements move or change" do
    calls <- liftEffect (Ref.new 0)
    result <- liftEffect do
      parts <- createRoot \_ -> do
        state /\ setState <- Store.createKeyedStore (keyed [ todo 1 "a", todo 2 "b", todo 3 "c" ])
        rows <- mapArray (Store.items state) \row _ -> do
          liftSetup (Ref.modify_ (_ + 1) calls)
          pure (value (focus (key @"title") row))
        -- Solid only keeps element identity across a reconcile while the element is observed.
        createEffect_ (rows >>= sequence) (\_ -> pure unit)
        pure { rows, setState }
      flush
      withFlush $ Store.reconcileBy parts.setState (keyed [ todo 3 "c", { id: 1, title: "a2", done: true } ])
      traverseGet =<< getCommitted parts.rows
    result `shouldEqual` [ "c", "a2" ]
    liftEffect (Ref.read calls) >>= shouldEqual 3

  solidIt "snapshots are immutable and the initial value is never mutated" do
    result <- liftEffect do
      let initial = { count: 1, tags: [ "x" ] }
      state /\ setState <- createStore initial
      before <- Store.snapshot state
      withFlush $ Store.update setState $
        Store.at (key @"count") (Store.set 2) <> Store.at (key @"tags") (Store.push "y")
      after <- Store.snapshot state
      pure { initial, before, after }
    result `shouldEqual`
      { initial: { count: 1, tags: [ "x" ] }
      , before: { count: 1, tags: [ "x" ] }
      , after: { count: 2, tags: [ "x", "y" ] }
      }

  solidIt "set at the root replaces the whole value" do
    result <- liftEffect do
      state /\ setState <- createStore { a: 1, b: "b" }
      withFlush $ Store.update setState (Store.set { a: 2, b: "c" })
      Store.snapshot state
    result `shouldEqual` { a: 2, b: "c" }

  solidIt "createProjection derives a store from signals" do
    result <- liftEffect do
      parts <- createRoot \_ -> do
        prefix /\ setPrefix <- createSignal "x"
        projected <- Store.createProjection
          (prefix <#> \p -> Store.at (key @"label") (Store.set (p <> "!")))
          { label: "" }
        pure { projected, setPrefix }
      flush
      before <- getCommitted (value (focus (key @"label") parts.projected))
      withFlush (Signal.set parts.setPrefix "y")
      after <- getCommitted (value (focus (key @"label") parts.projected))
      pure { before, after }
    result `shouldEqual` { before: "x!", after: "y!" }

  solidIt "createSelector notifies only the rows whose selection changed" do
    log <- liftEffect (Ref.new [])
    setSelected <- liftEffect $ createRoot \_ -> do
      selected /\ setSelected <- createSignal 1
      isSelected <- Store.createSelector identity selected
      for_' [ 1, 2, 3 ] \id ->
        createEffect_ (isSelected id) \on -> logTo log (show id <> "=" <> show on)
      pure setSelected
    settle
    liftEffect (Ref.write [] log)
    liftEffect (Signal.set setSelected 2)
    settle
    entries <- liftEffect (Ref.read log)
    Array.sort entries `shouldEqual` [ "1=false", "2=true" ]

  solidIt "reconcileByPosition keeps each position's element" do
    result <- liftEffect do
      state /\ setState <- createStore { rows: [ { label: "a" }, { label: "b" } ] }
      let rows = focus (key @"rows") state
      before <- getCommitted (Store.items rows)
      withFlush (Store.update setState (Store.at (key @"rows") (Store.reconcileByPosition [ { label: "x" }, { label: "b" } ])))
      after <- getCommitted (Store.items rows)
      labels <- getCommitted (value rows)
      pure { same: map (const true) before == map (const true) after, labels: _.label <$> labels }
    result `shouldEqual` { same: true, labels: [ "x", "b" ] }

  solidIt "createDerivedStore can be updated locally until its source changes" do
    result <- liftEffect do
      parts <- createRoot \_ -> do
        source /\ setSource <- createSignal "a"
        store /\ setStore <- Store.createDerivedStore (source <#> \s -> Store.at (key @"label") (Store.set s)) { label: "" }
        pure { store, setStore, setSource }
      flush
      let label = getCommitted (value (focus (key @"label") parts.store))
      derived <- label
      withFlush (Store.update parts.setStore (Store.at (key @"label") (Store.set "local")))
      local <- label
      withFlush (Signal.set parts.setSource "b")
      rederived <- label
      pure { derived, local, rederived }
    result `shouldEqual` { derived: "a", local: "local", rederived: "b" }

  solidIt "createProjectionAsync applies the update when the Aff finishes" do
    loads <- liftEffect (Ref.new 0)
    parts <- liftEffect $ createRoot \_ -> do
      id /\ setId <- createSignal 1
      store /\ refreshStore <- Store.createProjectionAsync
        ( id <#> \n -> Unsafe.load do
            liftEffect (Ref.modify_ (_ + 1) loads)
            delay (Milliseconds 5.0)
            pure (Store.at (key @"label") (Store.set ("item " <> show n)))
        )
        { label: "" }
      pure { label: value (focus (key @"label") store), refreshStore, setId }
    resolve parts.label >>= shouldEqual "item 1"
    previous <- refreshAff parts.refreshStore
    liftEffect (Ref.read loads) >>= shouldEqual 2
    liftEffect (Signal.set parts.setId 2 *> flush)
    resolve parts.label >>= shouldEqual "item 2"
    previous.label `shouldEqual` "item 1"

  solidIt "an async projection renders under loading, rows included" do
    let
      list = Component.component \_ -> do
        store /\ _ <- Store.createProjectionAsync
          (pure (Async.delay (Milliseconds 5.0) $> Store.atKey @"people" (Store.set [ { name: "ada" }, { name: "lin" } ])))
          { people: [] :: Array { name :: String } }
        pure $ Control.awaitStore (text "loading") store \ready ->
          H.ul {} [ Control.forEach (Store.items (Store.focusKey @"people" ready)) \row -> pure (H.li {} (value (Store.focusKey @"name" row))) ]
    { mounted, first } <- mountFirstText (Component.element list {})
    first `shouldEqual` "loading"
    waitForHtml "<ul><li>ada</li><li>lin</li></ul>" mounted
    liftEffect mounted.dispose

  solidIt "createSelector handles __proto__ string keys safely" do
    result <- liftEffect do
      parts <- createRoot \_ -> do
        selected /\ setSelected <- createSignal "__proto__"
        isSelected <- Store.createSelector identity selected
        pure { isSelected, setSelected }
      flush
      a <- getCommitted (parts.isSelected "__proto__")
      b <- getCommitted (parts.isSelected "other")
      withFlush (Signal.set parts.setSelected "other")
      c <- getCommitted (parts.isSelected "__proto__")
      d <- getCommitted (parts.isSelected "other")
      pure { a, b, c, d }
    result `shouldEqual` { a: true, b: false, c: false, d: true }

  solidIt "reconcileBy handles a key field named length without crashing on array length changes" do
    let
      first = case Keyed.fromArray @"length" [ { length: 1, label: "a" }, { length: 2, label: "b" } ] of
        Right rows -> rows
        Left _ -> case Keyed.fromArray @"length" [] of
          Right emptyRows -> emptyRows
          Left _ -> unsafeCrashWith "empty"
      second = case Keyed.fromArray @"length" [ { length: 2, label: "b2" } ] of
        Right rows -> rows
        Left _ -> first
    result <- liftEffect do
      store /\ writer <- Store.createKeyedStore first
      withFlush (Store.reconcileBy writer second)
      getCommitted (value store)
    result `shouldEqual` [ { length: 2, label: "b2" } ]

  solidIt "newtype-wrapped records in a store do not poison shared plain records" do
    let shared = { name: "ada" }
    result <- liftEffect do
      _ /\ _ <- createStore { wrapped: WrappedRecord shared }
      plain /\ setPlain <- createStore { user: shared }
      runs <- Ref.new 0
      _ <- createRoot \_ ->
        createEffect_ (value (focus (key @"user") plain)) \_ -> Scope.modifyRef (_ + 1) runs
      flush
      withFlush (Store.update setPlain (Store.atKey @"user" (Store.atKey @"name" (Store.set "grace"))))
      after <- getCommitted (value (focus (key @"user") plain))
      count <- Ref.read runs
      pure { original: shared.name, updated: after.name, notified: count > 1 }
    result `shouldEqual` { original: "ada", updated: "grace", notified: true }

  solidIt "rejected Collection.applyChanges and missing Collection.patch do not notify readers" do
    let
      initial = keyed [ todo 1 "first" ]
      next = keyed [ todo 1 "second" ]
    runs <- liftEffect (Ref.new 0)
    localRuns <- liftEffect (Ref.new 0)
    outcome <- liftEffect do
      versioned <- Store.versionedCollection (Collection.snapshot (Revision 2) initial)
      local <- Store.collection @"id" initial
      _ <- createRoot \_ -> do
        createEffect_ (Store.rows versioned) \_ -> Scope.modifyRef (_ + 1) runs
        createEffect_ (Store.rows local) \_ -> Scope.modifyRef (_ + 1) localRuns
      flush
      stale <- withFlush (Store.applyChanges versioned (Store.changes (Revision 1) (Collection.snapshot (Revision 3) next)))
      withFlush (Store.patch local 999 { title: "nope" })
      pure stale
    outcome `shouldEqual` Store.Stale
    liftEffect (Ref.read runs) >>= shouldEqual 1
    liftEffect (Ref.read localRuns) >>= shouldEqual 1

  solidIt "focusKey and atKey shorten one-key paths" do
    result <- liftEffect do
      state /\ setState <- createStore { profile: { name: "ada" } }
      withFlush (Store.update setState (Store.atKey @"profile" (Store.atKey @"name" (Store.set "grace"))))
      getCommitted (value (Store.focusKey @"name" (Store.focusKey @"profile" state)))
    result `shouldEqual` "grace"

  where
  traverseGet = traverse getCommitted
  for_' xs f = void (traverse f xs)
