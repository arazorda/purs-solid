-- | Draft Stores, from the Solid 2.0 homepage: a cart that updates per field.
module Examples.SolidSite.Stores
  ( app
  , main
  ) where

import Prelude

import Data.Array as Array
import Data.Foldable (sum)
import Data.Tuple.Nested ((/\))
import Effect (Effect)
import Effect.Ref as Ref
import Solid.Component (setup)
import Solid.Control as C
import Solid.DOM.HTML as H
import Solid.JSX (JSX, fragment, text)
import Solid.Setup (liftSetup)
import Solid.Signal (get)
import Solid.Store (at, createStore, eachWhere, filter, focus, items, modify, push, update, value)
import Solid.Web (mountAt)

-- region ex-stores
app :: JSX
app = setup do
  cart /\ setCart <- createStore
    { items:
        [ { id: 1, name: "Stickers", price: 3, qty: 2 }
        , { id: 2, name: "T-shirt", price: 25, qty: 1 }
        ]
    }
  nextId <- liftSetup $ Ref.new 2

  let
    rows = focus @"items" cart
    total = value rows <#> \list -> sum (list <#> \item -> item.price * item.qty)

    change row by = do
      id <- get $ value $ focus @"id" row
      update setCart $ at @"items" $
        eachWhere (\item -> item.id == id) (at @"qty" (modify (_ + by))) <> filter (\item -> item.qty > 0)

    addMug = do
      id <- Ref.modify (_ + 1) nextId
      update setCart $ at @"items" $ push { id, name: "Mug #" <> show id, price: 12, qty: 1 }

    cartItem row = H.li {}
      [ text (value (focus @"name" row))
      , text ": "
      , text (show <$> value (focus @"qty" row))
      , text " × $"
      , text (show <$> value (focus @"price" row))
      , text " "
      , H.button { onClick: \_ -> change row 1 } "+"
      , H.button { onClick: \_ -> change row (-1) } "−"
      ]

  pure $ fragment
    [ H.ul {}
        [ C.whenElse (Array.null <$> value rows) (H.li {} "Your cart is empty.") (C.forEach (items rows) cartItem) ]
    , H.button { onClick: \_ -> addMug } "Add a mug"
    , H.p {} (total <#> \n -> "Total: $" <> show n)
    ]

-- endregion

main :: Effect Unit
main = mountAt "app" app
