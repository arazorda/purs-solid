module Solid.Sanitize
  ( sanitize
  ) where

import Solid.DOM (TrustedHtml)

-- | Makes HTML from users safe for `innerHTML`: keeps basic formatting and
-- | links, and drops the rest. Needs the npm package `sanitize-html`, which is
-- | large: call it in a server function, which can return `TrustedHtml`, to keep
-- | it out of the browser.
foreign import sanitize :: String -> TrustedHtml
