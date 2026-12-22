-- | Rows benchmark, modelled on js-framework-benchmark (keyed).
module Bench.Rows
  ( main
  ) where

import Prelude

import DOM.HTML.Indexed.ButtonType (ButtonType(..))
import Data.Array as Array
import Data.FoldableWithIndex (forWithIndex_)
import Data.Maybe (fromMaybe)
import Data.Traversable (for)
import Data.Tuple.Nested ((/\))
import Effect (Effect)
import Effect.Ref as Ref
import Solid.Component (setup)
import Solid.Control as C
import Solid.DOM.HTML as H
import Solid.JSX (JSX)
import Solid.Setup (liftSetup)
import Solid.Signal (Accessor, Setter, createSignal, get, modify, set)
import Solid.Store (createSelector)
import Solid.Web (mountAt)

type RowItem =
  { id :: Int
  , label :: Accessor String
  , setLabel :: Setter String
  }

adjectives :: Array String
adjectives =
  [ "pretty", "large", "big", "small", "tall", "short", "long", "handsome", "plain", "quaint", "clean", "elegant", "easy", "angry", "crazy", "helpful", "mushy", "odd", "unsightly", "adorable", "important", "inexpensive", "cheap", "expensive", "fancy" ]

colours :: Array String
colours =
  [ "red", "yellow", "blue", "green", "pink", "brown", "purple", "brown", "white", "black", "orange" ]

nouns :: Array String
nouns =
  [ "table", "chair", "house", "bbq", "desk", "car", "pony", "cookie", "sandwich", "burger", "pizza", "mouse", "keyboard" ]

buildRows :: Ref.Ref Int -> Ref.Ref Int -> Int -> Effect (Array RowItem)
buildRows seed nextId count = for (Array.range 1 count) \_ -> do
  id <- Ref.modify (_ + 1) nextId
  adjective <- pick adjectives
  colour <- pick colours
  noun <- pick nouns
  label /\ setLabel <- createSignal (adjective <> " " <> colour <> " " <> noun)
  pure { id, label, setLabel }
  where
  pick words = do
    next <- Ref.modify (\n -> (n * 75 + 74) `mod` 65537) seed
    pure $ fromMaybe "" $ Array.index words (next `mod` Array.length words)

swapAt :: Int -> Int -> Array RowItem -> Array RowItem
swapAt i j rows = fromMaybe rows do
  a <- Array.index rows i
  b <- Array.index rows j
  Array.updateAt i b rows >>= Array.updateAt j a

app :: JSX
app = setup do
  seed <- liftSetup $ Ref.new 42
  nextId <- liftSetup $ Ref.new 0
  rows /\ setRows <- createSignal []
  selected /\ setSelected <- createSignal 0
  isSelected <- createSelector selected

  let
    build = buildRows seed nextId

    updateEveryTenth = do
      current <- get rows
      forWithIndex_ current \i row -> when (i `mod` 10 == 0) $ modify row.setLabel (_ <> " !!!")

    button id label action = H.div { class: "col-sm-6 smallpad" }
      [ H.button { id, type: ButtonButton, class: "btn btn-primary btn-block", onClick: \_ -> action } label ]

    renderRow row = H.tr { class: { danger: isSelected row.id } }
      [ H.td { class: "col-md-1" } (show row.id)
      , H.td { class: "col-md-4" } [ H.a { onClick: \_ -> set setSelected row.id } row.label ]
      , H.td { class: "col-md-1" }
          [ H.a { onClick: \_ -> modify setRows (Array.filter \{ id } -> id /= row.id) }
              [ H.span { class: "glyphicon glyphicon-remove", "aria-hidden": true } [] ]
          ]
      , H.td { class: "col-md-6" } []
      ]

  pure $ H.div { class: "container" }
    [ H.div { class: "jumbotron" }
        [ H.div { class: "row" }
            [ H.div { class: "col-md-6" } [ H.h1 {} "purs-solid" ]
            , H.div { class: "col-md-6" }
                [ H.div { class: "row" }
                    [ button "run" "Create 1,000 rows" $ build 1000 >>= set setRows
                    , button "runlots" "Create 10,000 rows" $ build 10000 >>= set setRows
                    , button "add" "Append 1,000 rows" $ build 1000 >>= \fresh -> modify setRows (_ <> fresh)
                    , button "update" "Update every 10th row" updateEveryTenth
                    , button "clear" "Clear" $ set setRows []
                    , button "swaprows" "Swap Rows" $ modify setRows (swapAt 1 998)
                    ]
                ]
            ]
        ]
    , H.table { class: "table table-hover table-striped test-data" }
        [ H.tbody { id: "tbody" } [ C.forEach rows renderRow ] ]
    , H.span { class: "preloadicon glyphicon glyphicon-remove", "aria-hidden": true } []
    ]

main :: Effect Unit
main = mountAt "main" app
