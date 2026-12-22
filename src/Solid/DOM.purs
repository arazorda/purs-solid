-- | Elements take a record of props and their children:
-- |
-- | ```purescript
-- | H.div { id: "card", class: { selected: isSelected }, "data-testid": "card" }
-- |   [ H.a { href: "/docs", onClick: \_ -> track } "Docs"
-- |   , H.span {} (show <$> count)
-- |   ]
-- | ```
-- |
-- | Each field is checked against the element's row (`Solid.DOM.HTML`,
-- | `Solid.DOM.SVG`). Attributes take a value or an `Accessor`, events take
-- | `event -> Effect Unit`. Besides the row:
-- |
-- | - `ref`: runs with the element, typed as its DOM type, before it's attached.
-- | - `class`: a string, or a record of toggles (`{ done: isDone }`).
-- | - `style`: CSS text, or a record of properties (`{ color: colour }`).
-- | - `innerHTML`: a `TrustedHtml`. Leave the children empty.
-- | - `"aria-*"`, typed by `Solid.DOM.Aria`, `role` and `"data-*"`.
-- |
-- | A URL attribute with a `javascript:` URL is dropped.
module Solid.DOM
  ( module Exports
  , unsafeTrustedHtml
  , customElement
  , targetValue
  , targetChecked
  ) where

import DOM.HTML.Indexed as I
import Effect (Effect)
import Solid.Internal.Props (class Children, class Props, TrustedHtml(..), typedElement)
import Solid.Internal.Props (class Children, class Props, TrustedHtml) as Exports
import Solid.JSX (JSX)
import Web.DOM.Element (Element)
import Web.Event.Event (Event)

-- | For HTML that is safe to insert: sanitized, or written by you.
unsafeTrustedHtml :: String -> TrustedHtml
unsafeTrustedHtml = TrustedHtml

customElement
  :: forall props children
   . Props ("$element" :: Element | I.Interactive ()) props
  => Children children
  => String
  -> Record props
  -> children
  -> JSX
customElement = typedElement @("$element" :: Element | I.Interactive ()) false

-- | The value of the input the handler is on.
foreign import targetValue :: Event -> Effect String

-- | Whether the checkbox the handler is on is checked.
foreign import targetChecked :: Event -> Effect Boolean
