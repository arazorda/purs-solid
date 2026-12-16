-- | Solid 2.0 TodoMVC: three-layer state architecture (persistent localStorage
-- | API with ~33% simulated write failures, ephemeral per-item error/retry
-- | overlay, and optimistic action transitions), hash routing, <Loading>, and
-- | top-level <Errored> boundary.
module Examples.TodoMVC
  ( Filter(..)
  , ServerTodo
  , Todo
  , TodoError(..)
  , todoApp
  , main
  ) where

import Prelude

import DOM.HTML.Indexed.InputType (InputType(..))
import Data.Array as Array
import Data.Either (Either(..))
import Data.Foldable (all, foldl)
import Data.Generic.Rep (class Generic)
import Data.Maybe (Maybe(..), fromMaybe, isJust)
import Data.String as String
import Data.Tuple.Nested ((/\))
import Effect (Effect)
import Effect.Aff (Milliseconds(..))
import Effect.Exception (error, message)
import Solid.Action as Action
import Solid.Async as Async
import Solid.Boundary as Boundary
import Solid.Browser as Browser
import Solid.Codec as Codec
import Solid.Component as Component
import Solid.Control as Control
import Solid.DOM.HTML as H
import Solid.Event as Event
import Solid.JSX (JSX, text)
import Solid.JSX as JSX
import Solid.KeyedArray as Keyed
import Solid.Owned as Owned
import Solid.Reactivity (createMemo, deriveMemo)
import Solid.Refined (urlOrHash)
import Solid.Scope as Scope
import Solid.Setup (newRef)
import Solid.Signal (Accessor, bindingSetter, bindingValue, createBinding, createSignal, set)
import Solid.Store (Store, focusKey, value)
import Solid.Store as Store
import Solid.Web (mount)
import Web.UIEvent.KeyboardEvent as KeyboardEvent

data Filter
  = All
  | Active
  | Completed

derive instance eqFilter :: Eq Filter

parseHash :: String -> Filter
parseHash = case _ of
  "#/active" -> Active
  "#/completed" -> Completed
  _ -> All

type ServerTodo =
  { id :: String
  , title :: String
  , completed :: Boolean
  }

-- region ex-todo-types
data TodoError
  = RetryAdd ServerTodo
  | RetryRemove String
  | RetryToggle String Boolean

derive instance eqTodoError :: Eq TodoError
derive instance genericTodoError :: Generic TodoError _

errorLabel :: TodoError -> String
errorLabel = case _ of
  RetryAdd _ -> "addTodo"
  RetryRemove _ -> "removeTodo"
  RetryToggle _ _ -> "toggleTodo"

-- endregion

type ErrorEntry =
  { id :: String
  , error :: TodoError
  }

type Todo =
  { id :: String
  , title :: String
  , completed :: Boolean
  , pending :: Boolean
  , error :: Maybe TodoError
  }

toViewTodo :: ServerTodo -> Todo
toViewTodo t = { id: t.id, title: t.title, completed: t.completed, pending: false, error: Nothing }

visibleIn :: Filter -> Todo -> Boolean
visibleIn = case _ of
  All -> const true
  Active -> not <<< _.completed
  Completed -> _.completed

storageKey :: String
storageKey = "TODOS"

todosCodec :: Codec.Codec (Array ServerTodo)
todosCodec = Codec.derived

readStored :: Scope.Sink (Array ServerTodo)
readStored = do
  raw <- Boundary.readStorageSink todosCodec storageKey
  pure $ case raw of
    Right (Just list) -> list
    _ -> []

saveStored :: Array ServerTodo -> Async.Load Unit
saveStored list = do
  roll <- Async.perform Browser.random
  Async.delay (Milliseconds 400.0)
  if roll < 0.33 then
    Async.fail (error "Failed to Save")
  else
    void (Async.perform (Boundary.writeStorageSink todosCodec storageKey list))

insertSorted :: forall r. { id :: String | r } -> Array { id :: String | r } -> Array { id :: String | r }
insertSorted item xs = case Array.findIndex (\t -> t.id > item.id) xs of
  Just i -> fromMaybe (Array.snoc xs item) (Array.insertAt i item xs)
  Nothing -> Array.snoc xs item

apiGetTodos :: Async.Load (Array ServerTodo)
apiGetTodos = do
  list <- Async.perform readStored
  Async.delay (Milliseconds 400.0)
  pure list

apiAddTodo :: ServerTodo -> Async.Load Unit
apiAddTodo todo = do
  current <- Async.perform readStored
  saveStored (insertSorted todo current)

apiRemoveTodo :: String -> Async.Load Unit
apiRemoveTodo id = do
  current <- Async.perform readStored
  saveStored (Array.filter (\t -> t.id /= id) current)

apiToggleTodo :: String -> Boolean -> Async.Load Unit
apiToggleTodo id completed = do
  current <- Async.perform readStored
  if Array.any (\t -> t.id == id) current then
    saveStored (map (\t -> if t.id == id then t { completed = completed } else t) current)
  else do
    Async.delay (Milliseconds 400.0)
    Async.fail (error "Failed to Save")

apiToggleAll :: Array String -> Boolean -> Async.Load Unit
apiToggleAll ids completed = do
  current <- Async.perform readStored
  saveStored (map (\t -> if Array.elem t.id ids then t { completed = completed } else t) current)

apiClearCompleted :: Array String -> Async.Load Unit
apiClearCompleted ids = do
  current <- Async.perform readStored
  saveStored (Array.filter (\t -> not (Array.elem t.id ids)) current)

-- | Ephemeral error overlay (layer 2) applied on top of persistent storage
-- | (layer 1), underneath the optimistic transition overlay (layer 3).
applyErrors :: Array Todo -> Array ErrorEntry -> Array Todo
applyErrors = foldl applyOne
  where
  applyOne acc { id, error: err } = case err of
    RetryAdd serverTodo ->
      insertSorted ((toViewTodo serverTodo) { error = Just err }) acc
    RetryRemove _ ->
      map (\t -> if t.id == id then t { error = Just err } else t) acc
    RetryToggle _ _ ->
      map (\t -> if t.id == id then t { error = Just err } else t) acc

recordError :: String -> TodoError -> Array ErrorEntry -> Array ErrorEntry
recordError id err entries =
  if Array.any (\e -> e.id == id) entries then entries
  else Array.snoc entries { id, error: err }

clearError :: String -> Array ErrorEntry -> Array ErrorEntry
clearError id = Array.filter (\e -> e.id /= id)

padSeq :: Int -> String
padSeq n
  | n < 10 = "00000" <> show n
  | n < 100 = "0000" <> show n
  | n < 1000 = "000" <> show n
  | n < 10000 = "00" <> show n
  | n < 100000 = "0" <> show n
  | otherwise = show n

todoApp :: Component.Component {}
todoApp = Component.scoped \_ -> do
  filter /\ setFilter <- createSignal All
  Owned.onSettled (Browser.onHashChange (set setFilter <<< parseHash))

  errorsRef <- Component.setup (newRef ([] :: Array ErrorEntry))
  seqRef <- Component.setup (newRef 0)
  draft <- createBinding ""
  task <- Component.setup (Event.createTask Event.Parallel)

  -- region ex-todo-layers
  todos <- Component.setup $ Store.createOptimisticProjectionAsync
    ( pure do
        persisted <- apiGetTodos
        errors <- Async.perform (Scope.readRef errorsRef)
        let merged = applyErrors (map toViewTodo persisted) errors
        pure case Keyed.fromArray @"id" merged of
          Right keyed -> Store.reconcileKeyed keyed
          Left _ -> Store.reconcileByPosition merged
    )
    ([] :: Array Todo)

  let
    runAction :: forall a. (a -> Action.Action Unit) -> a -> Event.Event Unit
    runAction act arg = Action.dispatch task act arg (const (pure unit))

    addTodoAction todo = do
      Store.updateOptimistic todos.setter $
        Store.modify \list ->
          if Array.any (\x -> x.id == todo.id) list then
            map (\x -> if x.id == todo.id then x { pending = true } else x) list
          else
            Array.snoc list ((toViewTodo todo) { pending = true })
      outcome <- Action.await (Async.tryLoad (apiAddTodo todo))
      case outcome of
        Right _ -> Action.perform (Scope.modifyRef (clearError todo.id) errorsRef)
        Left _ -> Action.perform (Scope.modifyRef (recordError todo.id (RetryAdd todo)) errorsRef)
      Async.refresh todos.refresh
    -- endregion

    removeTodoAction id = do
      Store.updateOptimistic todos.setter (Store.filter \t -> t.id /= id)
      outcome <- Action.await (Async.tryLoad (apiRemoveTodo id))
      case outcome of
        Right _ -> Action.perform (Scope.modifyRef (clearError id) errorsRef)
        Left _ -> Action.perform (Scope.modifyRef (recordError id (RetryRemove id)) errorsRef)
      Async.refresh todos.refresh

    toggleTodoAction { id, completed } = do
      Store.updateOptimistic todos.setter $
        Store.eachWhere (\t -> t.id == id)
          (Store.atKey @"completed" (Store.set completed) <> Store.atKey @"pending" (Store.set true))
      outcome <- Action.await (Async.tryLoad (apiToggleTodo id completed))
      case outcome of
        Right _ -> Action.perform (Scope.modifyRef (clearError id) errorsRef)
        Left _ -> Action.perform (Scope.modifyRef (recordError id (RetryToggle id completed)) errorsRef)
      Async.refresh todos.refresh

    toggleAllAction { ids, completed } = do
      Store.updateOptimistic todos.setter $
        Store.eachWhere (\t -> Array.elem t.id ids)
          (Store.atKey @"completed" (Store.set completed) <> Store.atKey @"pending" (Store.set true))
      outcome <- Action.await (Async.tryLoad (apiToggleAll ids completed))
      case outcome of
        Right _ -> Action.perform (Scope.modifyRef (\es -> foldl (flip clearError) es ids) errorsRef)
        Left _ -> Action.perform (Scope.modifyRef (\es -> foldl (\acc id -> recordError id (RetryToggle id completed) acc) es ids) errorsRef)
      Async.refresh todos.refresh

    clearCompletedAction ids = do
      Store.updateOptimistic todos.setter (Store.filter (not <<< _.completed))
      outcome <- Action.await (Async.tryLoad (apiClearCompleted ids))
      case outcome of
        Right _ -> Action.perform (Scope.modifyRef (\es -> foldl (flip clearError) es ids) errorsRef)
        Left _ -> Action.perform (Scope.modifyRef (\es -> foldl (\acc id -> recordError id (RetryRemove id) acc) es ids) errorsRef)
      Async.refresh todos.refresh

    retryTodo = case _ of
      RetryAdd serverTodo -> runAction addTodoAction serverTodo
      RetryRemove id -> runAction removeTodoAction id
      RetryToggle id completed -> runAction toggleTodoAction { id, completed }

    onKeyDown raw event = case KeyboardEvent.key event of
      "Enter" -> do
        let title = String.trim raw
        when (title /= "") do
          set (bindingSetter draft) ""
          Event.flush
          seq <- Event.modifyRef (_ + 1) seqRef
          let id = padSeq seq
          Event.lift (runAction addTodoAction { id, title, completed: false })
      _ -> pure unit

    renderTodo :: Store Todo -> _
    renderTodo row = do
      let
        todo = value row
        completed = value (focusKey @"completed" row)
        pending = value (focusKey @"pending" row)
        err = value (focusKey @"error" row)
        visible = visibleIn <$> filter <*> todo
      pure $ Control.when visible $
        H.li
          { class:
              { todo: true
              , completed
              , pending
              , errored: isJust <$> err
              }
          }
          [ H.div { class: "view" }
              [ H.input
                  { class: "toggle"
                  , type: InputCheckbox
                  , checked: completed
                  , onCheckedChange: Event.handle (value (focusKey @"id" row)) \id next ->
                      runAction toggleTodoAction { id, completed: next }
                  }
              , H.label {} (value (focusKey @"title" row))
              , Control.showMaybe err \activeErr -> pure $
                  H.button
                    { class: "retry"
                    , title: (\e -> "Retry " <> errorLabel e) <$> activeErr
                    , onClick: Event.handle activeErr \e _ -> retryTodo e
                    }
                    []
              , H.button
                  { class: "destroy"
                  , onClick: Event.handle (value (focusKey @"id" row)) \id _ -> runAction removeTodoAction id
                  }
                  []
              ]
          ]

    filterLink :: String -> String -> Filter -> JSX
    filterLink label target which =
      H.li {}
        [ H.a
            { href: urlOrHash target
            , class: { selected: (_ == which) <$> filter }
            }
            label
        ]

    renderBody :: Store (Array Todo) -> JSX
    renderBody ready = Component.element body { ready }

    body :: Component.Component { ready :: Store (Array Todo) }
    body = Component.scoped \{ ready } -> do
      let
        list = value ready
        rows = Store.items ready
      hasTodos <- createMemo ((not <<< Array.null) <$> list)
      remaining <- createMemo (Array.length <<< Array.filter (not <<< _.completed) <$> list)
      completedCount <- createMemo (Array.length <<< Array.filter _.completed <$> list)
      hasCompleted <- deriveMemo ((_ > 0) <$> completedCount)
      allCompleted <- createMemo $ list <#> \xs -> not (Array.null xs) && all _.completed xs

      let
        toggleAllInput :: Accessor { ids :: Array String, completed :: Boolean }
        toggleAllInput = list <#> \xs ->
          let
            target = not (not (Array.null xs) && all _.completed xs)
          in
            { ids: map _.id (Array.filter (\t -> t.completed /= target) xs), completed: target }

        completedIds :: Accessor (Array String)
        completedIds = map _.id <<< Array.filter _.completed <$> list

      pure $ JSX.fragment
        [ Control.whenMemo hasTodos $
            H.section { class: "main" }
              [ H.input
                  { id: "toggle-all"
                  , class: "toggle-all"
                  , type: InputCheckbox
                  , checked: allCompleted
                  , onCheckedChange: Event.handle toggleAllInput \arg _ -> Event.lift (runAction toggleAllAction arg)
                  }
              , H.label { for: "toggle-all" } "Mark all as complete"
              , H.ul { class: "todo-list" } [ Control.forEach rows renderTodo ]
              ]
        , Control.whenMemo hasTodos $
            H.footer { class: "footer" }
              [ H.span { class: "todo-count" }
                  [ H.strong {} (show <$> remaining)
                  , text (remaining <#> \n -> if n == 1 then " item left" else " items left")
                  ]
              , H.ul { class: "filters" }
                  [ filterLink "All" "#/" All
                  , filterLink "Active" "#/active" Active
                  , filterLink "Completed" "#/completed" Completed
                  ]
              , Control.whenMemo hasCompleted $
                  H.button
                    { class: "clear-completed"
                    , onClick: Event.handle completedIds \ids _ -> Event.lift (runAction clearCompletedAction ids)
                    }
                    "Clear completed"
              ]
        ]

  pure $
    Control.errored
      ( \err reset -> pure $
          H.div { class: "app-error" }
            [ H.p {} (("Something went wrong: " <> _) <<< message <$> err)
            , H.button { onClick: Event.handler \_ -> reset } "Reset"
            ]
      )
      ( H.section { class: "todoapp" }
          [ H.header { class: "header" }
              [ H.h1 {} "todos"
              , H.input
                  { class: "new-todo"
                  , placeholder: "What needs to be done?"
                  , autofocus: true
                  , bindValue: draft
                  , onKeyDown: Event.handle (bindingValue draft) onKeyDown
                  }
              ]
          , Control.awaitStore (H.p { class: "loading" } "Loading…") todos.store renderBody
          ]
      )

main :: Effect Unit
main = mount (Component.element todoApp {})
