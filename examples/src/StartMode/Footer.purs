module Examples.StartMode.Footer
  ( footer
  ) where

import Solid.DOM.HTML as H
import Solid.JSX (JSX)

footer :: { label :: String } -> JSX
footer { label } = H.footer { id: "footer" } label
