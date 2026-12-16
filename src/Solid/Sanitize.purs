-- | Allow a small set of formatting tags and links in user-provided HTML.
-- | Install sanitize-html to use this optional module.
module Solid.Sanitize (sanitize, module Exports) where

import Solid.Internal.Html (TrustedHtml)
import Solid.Internal.Html (TrustedHtml) as Exports

foreign import sanitize :: String -> TrustedHtml
