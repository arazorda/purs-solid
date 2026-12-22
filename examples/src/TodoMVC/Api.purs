-- | The server of the TodoMVC example: `localStorage`, with 400 ms of latency
-- | and every third write failing.
module Examples.TodoMVC.Api
  ( Saved
  , Change(..)
  , changedIds
  , getTodos
  , save
  ) where

import Prelude

import Data.Argonaut.Decode (decodeJson, parseJson)
import Data.Argonaut.Encode (toJsonString)
import Data.Array as Array
import Data.Either (hush)
import Data.Maybe (fromMaybe)
import Effect (Effect)
import Effect.Aff (Aff, Milliseconds(..), delay, error, throwError)
import Effect.Class (liftEffect)
import Effect.Random (random)
import Web.HTML (window)
import Web.HTML.Window (localStorage)
import Web.Storage.Storage (getItem, setItem)

type Saved = { id :: Int, title :: String, completed :: Boolean }

data Change
  = Add Saved
  | Remove (Array Int)
  | Complete Boolean (Array Int)

changedIds :: Change -> Array Int
changedIds = case _ of
  Add todo -> [ todo.id ]
  Remove ids -> ids
  Complete _ ids -> ids

getTodos :: Aff (Array Saved)
getTodos = delay (Milliseconds 400.0) *> liftEffect stored

save :: Change -> Aff Unit
save change = do
  delay (Milliseconds 400.0)
  roll <- liftEffect random
  when (roll < 0.33) $ throwError $ error "Failed to save"
  liftEffect do
    todos <- apply change <$> stored
    window >>= localStorage >>= setItem "TODOS" (toJsonString todos)
  where
  apply = case _ of
    Add todo -> (_ <> [ todo ])
    Remove ids -> Array.filter (not <<< (_ `Array.elem` ids) <<< _.id)
    Complete completed ids -> map \todo -> if todo.id `Array.elem` ids then todo { completed = completed } else todo

stored :: Effect (Array Saved)
stored = do
  item <- window >>= localStorage >>= getItem "TODOS"
  pure $ fromMaybe [] (item >>= hush <<< (parseJson >=> decodeJson))
