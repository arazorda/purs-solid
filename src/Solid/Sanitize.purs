module Solid.Sanitize
  ( sanitize
  ) where

import Solid.DOM (TrustedHtml)

-- | Makes HTML from users safe for `innerHTML`: keeps basic formatting and
-- | links, and drops the rest. Needs the npm package `sanitize-html`.
foreign import sanitize :: String -> TrustedHtml
