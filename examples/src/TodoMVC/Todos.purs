-- | Three-layer reactive state architecture for TodoMVC:
-- |   3. Optimistic  (transition-scoped) -- Store.updateOptimistic inside Action
-- |   2. Ephemeral   (UI-scoped)         -- typed TodoError overlay applied under (3)
-- |   1. Persistent  (durable)           -- Api.getTodos from localStorage
module Examples.TodoMVC.Todos
  ( Todo
  , TodoError(..)
  , TodoActions
  , TodosState
  , errorLabel
  , createTodos
  ) where

import Prelude

import Data.Array as Array
import Data.Either (Either(..))
import Data.Foldable (foldl)
import Data.Generic.Rep (class Generic)
import Data.Maybe (Maybe(..))
import Examples.TodoMVC.Api (ServerTodo, insertSorted)
import Examples.TodoMVC.Api as Api
import Solid.Action as Action
import Solid.Async as Async
import Solid.Component (Owned)
import Solid.Component as Component
import Solid.Event as Event
import Solid.KeyedArray as Keyed
import Solid.Scope as Scope
import Solid.Setup (newRef)
import Solid.Store (AsyncStore)
import Solid.Store as Store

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

type TodoActions =
  { addTodo :: String -> Event.Event Unit
  , removeTodo :: String -> Event.Event Unit
  , toggleTodo :: String -> Boolean -> Event.Event Unit
  , toggleAll :: Array String -> Boolean -> Event.Event Unit
  , clearCompleted :: Array String -> Event.Event Unit
  , retryTodo :: TodoError -> Event.Event Unit
  }

type TodosState =
  { store :: AsyncStore (Array Todo)
  , actions :: TodoActions
  }

toViewTodo :: ServerTodo -> Todo
toViewTodo t = { id: t.id, title: t.title, completed: t.completed, pending: false, error: Nothing }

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

createTodos :: forall s. Owned s TodosState
createTodos = do
  errorsRef <- Component.setup (newRef ([] :: Array ErrorEntry))
  seqRef <- Component.setup (newRef 0)
  task <- Component.setup (Event.createTask Event.Parallel)

  -- region ex-todo-layers
  todos <- Component.setup $ Store.createOptimisticProjectionAsync
    ( pure do
        persisted <- Api.getTodos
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
      outcome <- Action.await (Async.tryLoad (Api.addTodo todo))
      case outcome of
        Right _ -> Action.perform (Scope.modifyRef (clearError todo.id) errorsRef)
        Left _ -> Action.perform (Scope.modifyRef (recordError todo.id (RetryAdd todo)) errorsRef)
      Async.refresh todos.refresh
    -- endregion

    removeTodoAction id = do
      Store.updateOptimistic todos.setter (Store.filter \t -> t.id /= id)
      outcome <- Action.await (Async.tryLoad (Api.removeTodo id))
      case outcome of
        Right _ -> Action.perform (Scope.modifyRef (clearError id) errorsRef)
        Left _ -> Action.perform (Scope.modifyRef (recordError id (RetryRemove id)) errorsRef)
      Async.refresh todos.refresh

    toggleTodoAction { id, completed } = do
      Store.updateOptimistic todos.setter $
        Store.eachWhere (\t -> t.id == id)
          (Store.atKey @"completed" (Store.set completed) <> Store.atKey @"pending" (Store.set true))
      outcome <- Action.await (Async.tryLoad (Api.toggleTodo id completed))
      case outcome of
        Right _ -> Action.perform (Scope.modifyRef (clearError id) errorsRef)
        Left _ -> Action.perform (Scope.modifyRef (recordError id (RetryToggle id completed)) errorsRef)
      Async.refresh todos.refresh

    toggleAllAction { ids, completed } = do
      Store.updateOptimistic todos.setter $
        Store.eachWhere (\t -> Array.elem t.id ids)
          (Store.atKey @"completed" (Store.set completed) <> Store.atKey @"pending" (Store.set true))
      outcome <- Action.await (Async.tryLoad (Api.toggleAll ids completed))
      case outcome of
        Right _ -> Action.perform (Scope.modifyRef (\es -> foldl (flip clearError) es ids) errorsRef)
        Left _ -> Action.perform (Scope.modifyRef (\es -> foldl (\acc id -> recordError id (RetryToggle id completed) acc) es ids) errorsRef)
      Async.refresh todos.refresh

    clearCompletedAction ids = do
      Store.updateOptimistic todos.setter (Store.filter (not <<< _.completed))
      outcome <- Action.await (Async.tryLoad (Api.clearCompleted ids))
      case outcome of
        Right _ -> Action.perform (Scope.modifyRef (\es -> foldl (flip clearError) es ids) errorsRef)
        Left _ -> Action.perform (Scope.modifyRef (\es -> foldl (\acc id -> recordError id (RetryRemove id) acc) es ids) errorsRef)
      Async.refresh todos.refresh

    addTodo title = do
      seq <- Event.modifyRef (_ + 1) seqRef
      runAction addTodoAction { id: padSeq seq, title, completed: false }

    retryTodo = case _ of
      RetryAdd serverTodo -> runAction addTodoAction serverTodo
      RetryRemove id -> runAction removeTodoAction id
      RetryToggle id completed -> runAction toggleTodoAction { id, completed }

  pure
    { store: todos.store
    , actions:
        { addTodo
        , removeTodo: runAction removeTodoAction
        , toggleTodo: \id completed -> runAction toggleTodoAction { id, completed }
        , toggleAll: \ids completed -> runAction toggleAllAction { ids, completed }
        , clearCompleted: runAction clearCompletedAction
        , retryTodo
        }
    }
