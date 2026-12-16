module Test.Core.Utility
  ( spec
  ) where

import Prelude

import Data.Either (Either(..))
import Data.Traversable (traverse)
import Data.Tuple.Nested ((/\))
import Effect.Class (liftEffect)
import Effect.Ref as Ref
import Solid.KeyedArray as Keyed
import Solid.Reactivity (withFlush)
import Solid.Root (createRoot)
import Solid.Signal (createSignal, getCommitted, set)
import Solid.Unsafe (liftSetup)
import Solid.Utility (mapArray, mapArrayBy, mapArrayUnkeyed, repeat, repeatFrom)
import Test.Solid (keyed, solidIt)
import Test.Spec (Spec, describe)
import Test.Spec.Assertions (shouldEqual)

spec :: Spec Unit
spec = describe "Solid.Utility" do
  solidIt "mapArray maps each item once while it stays in the list" do
    calls <- liftEffect (Ref.new 0)
    result <- liftEffect do
      parts <- createRoot \_ -> do
        items /\ setItems <- createSignal [ "a", "b" ]
        mapped <- mapArray items \item _ -> do
          liftSetup (Ref.modify_ (_ + 1) calls)
          pure ("<" <> item <> ">")
        pure { mapped, setItems }
      _ <- getCommitted parts.mapped
      withFlush (set parts.setItems [ "b", "a", "c" ])
      getCommitted parts.mapped
    result `shouldEqual` [ "<b>", "<a>", "<c>" ]
    liftEffect (Ref.read calls) >>= shouldEqual 3

  solidIt "mapArrayUnkeyed keeps one result per position" do
    calls <- liftEffect (Ref.new 0)
    liftEffect do
      parts <- createRoot \_ -> do
        items /\ setItems <- createSignal [ 1, 2 ]
        mapped <- mapArrayUnkeyed items \_ index -> do
          liftSetup (Ref.modify_ (_ + 1) calls)
          pure index
        pure { mapped, setItems }
      _ <- getCommitted parts.mapped
      withFlush (set parts.setItems [ 10, 20 ])
      void (getCommitted parts.mapped)
    liftEffect (Ref.read calls) >>= shouldEqual 2

  solidIt "mapArrayBy reuses results for items with the same key" do
    calls <- liftEffect (Ref.new 0)
    labels <- liftEffect do
      parts <- createRoot \_ -> do
        items /\ setItems <- createSignal [ { id: 1, label: "one" } ]
        mapped <- mapArrayBy (keyed <$> items) \item _ -> do
          liftSetup (Ref.modify_ (_ + 1) calls)
          pure (_.label <$> item)
        pure { mapped, setItems }
      _ <- getCommitted parts.mapped
      withFlush (set parts.setItems [ { id: 1, label: "uno" } ])
      rows <- getCommitted parts.mapped
      traverseGet rows
    labels `shouldEqual` [ "uno" ]
    liftEffect (Ref.read calls) >>= shouldEqual 1

  solidIt "repeat maps indices" do
    result <- liftEffect do
      mapped <- createRoot \_ -> do
        count /\ _ <- createSignal 3
        repeat count (pure <<< (_ * 2))
      getCommitted mapped
    result `shouldEqual` [ 0, 2, 4 ]

  solidIt "repeatFrom maps a moving window of indices" do
    result <- liftEffect do
      parts <- createRoot \_ -> do
        from /\ setFrom <- createSignal 10
        count /\ _ <- createSignal 3
        mapped <- repeatFrom from count (pure <<< show)
        pure { mapped, setFrom }
      before <- getCommitted parts.mapped
      withFlush (set parts.setFrom 20)
      after <- getCommitted parts.mapped
      pure { before, after }
    result `shouldEqual` { before: [ "10", "11", "12" ], after: [ "20", "21", "22" ] }

  solidIt "validation reports the first duplicate and filtering keeps cached keys" do
    (Keyed.keys <$> Keyed.fromArray @"id" [ { id: 1 }, { id: 2 }, { id: 2 }, { id: 1 } ]) `shouldEqual` Left (Keyed.DuplicateKey 2)
    let rows = keyed [ { id: 1, n: 0 }, { id: 2, n: 3 } ]
    (Keyed.keys <$> Keyed.insert { id: 1, n: 42 } rows) `shouldEqual` Left (Keyed.DuplicateKey 1)
    let changed = Keyed.sortBy (comparing _.n) (Keyed.update 1 { n: 5 } rows)
    Keyed.keys changed `shouldEqual` [ 2, 1 ]
    Keyed.toArray (Keyed.remove 2 changed) `shouldEqual` [ { id: 1, n: 5 } ]
    Keyed.keys (Keyed.filter (\r -> r.n < 4) changed) `shouldEqual` [ 2 ]

  where
  traverseGet = traverse getCommitted
