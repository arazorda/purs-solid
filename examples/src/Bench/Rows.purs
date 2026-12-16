-- | Rows benchmark, modelled on js-framework-benchmark (keyed).
module Bench.Rows
  ( main
  ) where

import Prelude

import DOM.HTML.Indexed.ButtonType (ButtonType(..))
import Data.Array as Array
import Data.Foldable (for_)
import Data.Maybe (fromMaybe)
import Data.Traversable (traverse)
import Data.Tuple.Nested ((/\))
import Effect (Effect)
import Effect.Ref as Ref
import Solid.Component as Component
import Solid.Control as Control
import Solid.DOM.HTML as H
import Solid.Event as Event
import Solid.JSX (JSX)
import Solid.KeyedArray (Reference, reference, deref)
import Solid.Setup (Setup, newRef)
import Solid.Signal (Accessor, Setter, createSignal, modify_, set)
import Solid.Store (createSelector)
import Solid.Web (mountAt)

type RowItem =
  { id :: Int
  , label :: Accessor String
  , setLabel :: Setter String
  }

adjectives :: Array String
adjectives =
  [ "pretty"
  , "large"
  , "big"
  , "small"
  , "tall"
  , "short"
  , "long"
  , "handsome"
  , "plain"
  , "quaint"
  , "clean"
  , "elegant"
  , "easy"
  , "angry"
  , "crazy"
  , "helpful"
  , "mushy"
  , "odd"
  , "unsightly"
  , "adorable"
  , "important"
  , "inexpensive"
  , "cheap"
  , "expensive"
  , "fancy"
  ]

colours :: Array String
colours =
  [ "red", "yellow", "blue", "green", "pink", "brown", "purple", "brown", "white", "black", "orange" ]

nouns :: Array String
nouns =
  [ "table"
  , "chair"
  , "house"
  , "bbq"
  , "desk"
  , "car"
  , "pony"
  , "cookie"
  , "sandwich"
  , "burger"
  , "pizza"
  , "mouse"
  , "keyboard"
  ]

nextIndex :: Ref.Ref Int -> Int -> Event.Event Int
nextIndex seed bound = do
  current <- Event.modifyRef (\s -> (s * 75 + 74) `mod` 65537) seed
  pure (current `mod` bound)

pick :: Ref.Ref Int -> Array String -> Event.Event String
pick seed words = do
  index <- nextIndex seed (Array.length words)
  pure (fromMaybe "" (Array.index words index))

buildRows :: Ref.Ref Int -> Ref.Ref Int -> Int -> Event.Event (Array (Reference RowItem))
buildRows seed nextId count = do
  traverse
    ( \_ -> do
        id <- Event.modifyRef (_ + 1) nextId
        adjective <- pick seed adjectives
        colour <- pick seed colours
        noun <- pick seed nouns
        label /\ setLabel <- createSignal (adjective <> " " <> colour <> " " <> noun)
        reference { id, label, setLabel }
    )
    (Array.range 1 count)

swapAt :: Int -> Int -> Array (Reference RowItem) -> Array (Reference RowItem)
swapAt i j rows = fromMaybe rows do
  a <- Array.index rows i
  b <- Array.index rows j
  Array.updateAt i b rows >>= Array.updateAt j a

app :: Component.Component {}
app = Component.component \_ -> do
  seed <- newRef 42
  nextId <- newRef 0
  rows /\ setRows <- createSignal ([] :: Array (Reference RowItem))
  selected /\ setSelected <- createSignal 0
  isSelected <- createSelector identity selected

  let
    replaceWith count = buildRows seed nextId count >>= set setRows

    append count = do
      fresh <- buildRows seed nextId count
      modify_ setRows (_ <> fresh)

    updateEveryTenth current = do
      for_ (Array.range 0 ((Array.length current - 1) / 10)) \i ->
        for_ (Array.index current (i * 10)) \row ->
          modify_ (deref row).setLabel (_ <> " !!!")

    removeRow id = modify_ setRows (Array.filter (\row -> (deref row).id /= id))

    button id label action = H.div { class: "col-sm-6 smallpad" }
      [ H.button { id, type: ButtonButton, class: "btn btn-primary btn-block", onClick: Event.handle rows \current _ -> action current } label ]

    renderRow :: RowItem -> Setup JSX
    renderRow row = pure $ H.tr { class: { danger: isSelected row.id } }
      [ H.td { class: "col-md-1" } (show row.id)
      , H.td { class: "col-md-4" } [ H.a { onClick: Event.handler \_ -> set setSelected row.id } row.label ]
      , H.td { class: "col-md-1" }
          [ H.a { onClick: Event.handler \_ -> removeRow row.id }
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
                    [ button "run" "Create 1,000 rows" (const (replaceWith 1000))
                    , button "runlots" "Create 10,000 rows" (const (replaceWith 10000))
                    , button "add" "Append 1,000 rows" (const (append 1000))
                    , button "update" "Update every 10th row" updateEveryTenth
                    , button "clear" "Clear" (const (set setRows []))
                    , button "swaprows" "Swap Rows" (const (modify_ setRows (swapAt 1 998)))
                    ]
                ]
            ]
        ]
    , H.table { class: "table table-hover table-striped test-data" }
        [ H.tbody { id: "tbody" } [ Control.forEachByReference rows renderRow ] ]
    , H.span { class: "preloadicon glyphicon glyphicon-remove", "aria-hidden": true } []
    ]

main :: Effect Unit
main = mountAt "main" (Component.element app {})
