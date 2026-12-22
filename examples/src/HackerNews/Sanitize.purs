module Examples.HackerNews.Sanitize
  ( sanitize
  ) where

import Prelude

import Solid.DOM (TrustedHtml, unsafeTrustedHtml)

foreign import sanitizeImpl :: String -> String

-- | Keeps basic formatting and links.
sanitize :: String -> TrustedHtml
sanitize = unsafeTrustedHtml <<< sanitizeImpl
