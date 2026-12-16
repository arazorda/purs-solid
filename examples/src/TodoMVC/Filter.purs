-- | Owner-scoped hash filter primitive for TodoMVC.
module Examples.TodoMVC.Filter
  ( Filter(..)
  , parseHash
  , visibleIn
  , createHashFilter
  ) where

import Prelude

import Data.Tuple.Nested ((/\))
import Solid.Browser as Browser
import Solid.Component (Owned)
import Solid.Owned as Owned
import Solid.Signal (Accessor, createSignal, set)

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

visibleIn :: forall r. Filter -> { completed :: Boolean | r } -> Boolean
visibleIn = case _ of
  All -> const true
  Active -> not <<< _.completed
  Completed -> _.completed

createHashFilter :: forall s. Owned s (Accessor Filter)
createHashFilter = do
  filter /\ setFilter <- createSignal All
  Owned.onSettled (Browser.onHashChange (set setFilter <<< parseHash))
  pure filter
