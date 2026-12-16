-- | Elements take a record of props and their children:
-- |
-- | ```purescript
-- | H.div { id: "card", class: { selected: isSelected }, "data-testid": "card" }
-- |   [ H.a { href: urlOrHash "/docs", onClick: Event.handler \_ -> track } "Docs"
-- |   , H.span {} (show <$> count)
-- |   ]
-- | ```
-- |
-- | Each field is checked against the element's row (`Solid.DOM.HTML`,
-- | `Solid.DOM.SVG`), and every attribute takes a value or an `Accessor`.
-- | Event fields (`onClick`, …) take `event -> Dispatch`. Besides the row:
-- |
-- | - `ref`: gets the element once it's created, typed by the element
-- |   (`HTMLInputElement` on `H.input`). It runs before the element is
-- |   attached, without an owner.
-- | - `class`: a string, or a record of class toggles (`{ done: isDone }`).
-- | - `style`: CSS text, or a record of properties (`{ color: colour }`).
-- | - `bindValue` / `bindChecked`: bind a field's value or a checkbox's
-- |   checked state to an opaque Binding created by createBinding.
-- | - onValueInput and onCheckedChange deliver the value synchronously.
-- | - Pass html (sanitize input) as the entire child for rich content.
-- | - `role`, and the `"aria-*"` attributes in `Solid.DOM.Aria`, typed by the
-- |   spec (`"aria-expanded": isOpen`, `"aria-checked": Aria.Mixed`).
-- | - `"data-*"`: any such attribute, as a string.
-- | - `"on:name"`: any event by DOM name. Solid delegates it when it's one of
-- |   the events Solid delegates.
-- |
-- | Children are one element, text (a `String` or an `Accessor String`) or an
-- | array of elements; mix text into an array with `Solid.JSX.text`.
module Solid.DOM
  ( module Exports
  , customElement
  , customEvent
  ) where

import Prelude

import DOM.HTML.Indexed as I
import Data.Argonaut.Core (Json)
import Data.Either (Either)
import Data.Maybe (Maybe(..))
import Solid.Codec (Codec, decode)
import Solid.Event as Event
import Solid.Internal.Html (TrustedHtml) as Exports
import Solid.Internal.Props (class Children, class Props, typedElement)
import Solid.Internal.Props (class Children, class Props, Html, html, targetChecked, targetValue) as Exports
import Solid.Internal.View (JSX, htmlNamespace)
import Solid.Internal.View (class ToBinding, JSX) as Exports
import Web.DOM.Element (Element)
import Web.Event.Event as DOM

-- | Accept a conservative subset of custom element names. Standard events
-- | keep their DOM types. Use data-* for data and on:name for custom events.
customElement :: forall props children. Props ("$element" :: Element | I.Interactive ()) props => Children children => String -> Record props -> children -> Maybe JSX
customElement tag attrs children
  | validTag tag = Just (typedElement @("$element" :: Element | I.Interactive ()) htmlNamespace tag attrs children)
  | otherwise = Nothing

-- | Decode CustomEvent.detail before delivering it to application code.
customEvent :: forall s a. Codec a -> (Either String a -> Event.EventFor s Unit) -> DOM.Event -> Event.DispatchFor s
customEvent codec respond = Event.handler (respond <<< decode codec <<< detail)

foreign import validTag :: String -> Boolean
foreign import detail :: DOM.Event -> Json
