-- | Solid 2.0 homepage Draft Stores example: shopping cart with fine-grained
-- | per-field updates and empty fallback.
module Examples.SolidSite.Stores
  ( app
  , main
  ) where

import Prelude

import Data.Foldable (foldl)
import Data.Tuple.Nested ((/\))
import Effect (Effect)
import Solid.Component as Component
import Solid.Control as Control
import Solid.DOM.HTML as H
import Solid.Event as Event
import Solid.JSX (text)
import Solid.JSX as JSX
import Solid.Reactivity (createMemo)
import Solid.Setup (newRef)
import Solid.Store (focusKey, value)
import Solid.Store as Store
import Solid.Web (mountAt)

type Item =
  { id :: Int
  , name :: String
  , price :: Int
  , qty :: Int
  }

-- region ex-stores
app :: Component.Component {}
app = Component.scoped \_ -> do
  cart /\ setCart <- Store.createStore
    { items:
        [ { id: 1, name: "Stickers", price: 3, qty: 2 }
        , { id: 2, name: "T-shirt", price: 25, qty: 1 }
        ] :: Array Item
    }
  nextId <- Component.setup (newRef 2)
  let
    itemsCursor = focusKey @"items" cart
    rows = Store.items itemsCursor

  total <- createMemo (foldl (\sum item -> sum + item.price * item.qty) 0 <$> value itemsCursor)

  let
    change id by =
      Store.update setCart $
        Store.atKey @"items"
          ( Store.eachWhere (\item -> item.id == id) (Store.atKey @"qty" (Store.modify (_ + by)))
              <> Store.filter (\item -> item.qty > 0)
          )

    addMug = do
      id <- Event.modifyRef (_ + 1) nextId
      Store.update setCart $
        Store.atKey @"items" (Store.push { id, name: "Mug #" <> show id, price: 12, qty: 1 })

    renderItem row = pure $ H.li {}
      [ text (value (focusKey @"name" row))
      , text ": "
      , text (show <$> value (focusKey @"qty" row))
      , text " × $"
      , text (show <$> value (focusKey @"price" row))
      , text " "
      , H.button { onClick: Event.handle (value (focusKey @"id" row)) \id _ -> change id 1 } "+"
      , H.button { onClick: Event.handle (value (focusKey @"id" row)) \id _ -> change id (-1) } "−"
      ]

  pure $ JSX.fragment
    [ H.ul {}
        [ Control.forEachElse rows renderItem (H.li {} "Your cart is empty.") ]
    , H.button { onClick: Event.handler \_ -> addMug } "Add a mug"
    , H.p {} ((\n -> "Total: $" <> show n) <$> total)
    ]

-- endregion

main :: Effect Unit
main = mountAt "app" (Component.element app {})
