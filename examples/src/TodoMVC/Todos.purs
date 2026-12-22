-- | The state of the TodoMVC example: the saved list with the failed changes
-- | marked on it, plus optimistic writes while a change is being saved.
module Examples.TodoMVC.Todos
  ( Todo
  , Todos
  , createTodos
  ) where

import Prelude

import Data.Array as Array
import Data.Either (either)
import Data.Foldable (foldl)
import Data.Map (Map)
import Data.Map as Map
import Data.Maybe (Maybe(..))
import Effect (Effect)
import Effect.Aff (launchAff_, try)
import Effect.Aff.Class (liftAff)
import Effect.Class (liftEffect)
import Effect.Ref as Ref
import Examples.TodoMVC.Api (Change(..), Saved, changedIds, getTodos, save)
import Solid.Action (action)
import Solid.Setup (Setup, liftSetup)
import Solid.Store (AsyncStore, Update, at, createAsyncStore, eachWhere, filter, push, set, update)

type Todo =
  { id :: Int
  , title :: String
  , completed :: Boolean
  , pending :: Boolean
  , failed :: Maybe Change
  }

type Todos = { list :: Array Todo }

toTodo :: Saved -> Todo
toTodo { id, title, completed } = { id, title, completed, pending: false, failed: Nothing }

withFailures :: Map Int Change -> Array Saved -> Array Todo
withFailures failures saved = Array.sortWith _.id (saved <> unsaved) <#> \todo ->
  (toTodo todo) { failed = Map.lookup todo.id failures }
  where
  unsaved = Array.fromFoldable (Map.values failures) >>= case _ of
    Add todo -> [ todo ]
    _ -> []

-- region ex-todo
createTodos :: Setup { store :: AsyncStore Todos, run :: Change -> Effect Unit }
createTodos = do
  failures <- liftSetup $ Ref.new Map.empty
  todos <- createAsyncStore $ pure do
    saved <- getTodos
    failed <- liftEffect $ Ref.read failures
    pure { list: withFailures failed saved }
  let
    run change = launchAff_ $ action do
      update todos.setter $ at @"list" $ optimistic change
      outcome <- liftAff $ try $ save change
      liftEffect $ Ref.modify_ (\failed -> foldl (record change outcome) failed (changedIds change)) failures
      liftEffect todos.refresh
  pure { store: todos.store, run }
  where
  record change outcome failed id = case change, Map.lookup id failed of
    Complete _ _, Just (Add _) -> failed -- It still has to be added.
    _, _ -> either (\_ -> Map.insert id (retry id change) failed) (\_ -> Map.delete id failed) outcome

  retry id = case _ of
    Add todo -> Add todo
    Remove _ -> Remove [ id ]
    Complete completed _ -> Complete completed [ id ]

optimistic :: Change -> Update (Array Todo)
optimistic = case _ of
  Add todo -> filter (\{ id } -> id /= todo.id) <> push (toTodo todo) { pending = true }
  Remove ids -> filter \{ id } -> not (Array.elem id ids)
  Complete completed ids -> eachWhere (\{ id } -> Array.elem id ids) $
    at @"completed" (set completed) <> at @"pending" (set true)

-- endregion
