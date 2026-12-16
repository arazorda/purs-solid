-- | Persistent layer for TodoMVC: localStorage backed by Codec.derived,
-- | with 400 ms simulated latency and ~33% write failures.
module Examples.TodoMVC.Api
  ( ServerTodo
  , insertSorted
  , getTodos
  , addTodo
  , removeTodo
  , toggleTodo
  , toggleAll
  , clearCompleted
  ) where

import Prelude

import Data.Array as Array
import Data.Either (Either(..))
import Data.Maybe (Maybe(..), fromMaybe)
import Effect.Aff (Milliseconds(..))
import Effect.Exception (error)
import Solid.Async as Async
import Solid.Boundary as Boundary
import Solid.Browser as Browser
import Solid.Codec as Codec
import Solid.Scope as Scope

type ServerTodo =
  { id :: String
  , title :: String
  , completed :: Boolean
  }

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

getTodos :: Async.Load (Array ServerTodo)
getTodos = do
  list <- Async.perform readStored
  Async.delay (Milliseconds 400.0)
  pure list

addTodo :: ServerTodo -> Async.Load Unit
addTodo todo = do
  current <- Async.perform readStored
  saveStored (insertSorted todo current)

removeTodo :: String -> Async.Load Unit
removeTodo id = do
  current <- Async.perform readStored
  saveStored (Array.filter (\t -> t.id /= id) current)

toggleTodo :: String -> Boolean -> Async.Load Unit
toggleTodo id completed = do
  current <- Async.perform readStored
  if Array.any (\t -> t.id == id) current then
    saveStored (map (\t -> if t.id == id then t { completed = completed } else t) current)
  else do
    Async.delay (Milliseconds 400.0)
    Async.fail (error "Failed to Save")

toggleAll :: Array String -> Boolean -> Async.Load Unit
toggleAll ids completed = do
  current <- Async.perform readStored
  saveStored (map (\t -> if Array.elem t.id ids then t { completed = completed } else t) current)

clearCompleted :: Array String -> Async.Load Unit
clearCompleted ids = do
  current <- Async.perform readStored
  saveStored (Array.filter (\t -> not (Array.elem t.id ids)) current)
