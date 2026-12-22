module Solid.Sanitize
  ( SanitizeOptions
  , sanitize
  , sanitizeWith
  ) where

import Foreign.Object (Object)
import Prim.Row as Row
import Solid.DOM (TrustedHtml)

type SanitizeOptions =
  ( allowedTags :: Array String
  , allowedAttributes :: Object (Array String)
  , allowedClasses :: Object (Array String)
  , allowedSchemes :: Array String
  )

-- | Makes HTML from users safe for `innerHTML`: keeps basic formatting and
-- | links, and drops the rest. Needs the npm package `sanitize-html`, which is
-- | large: call it in a server function, which can return `TrustedHtml`, to keep
-- | it out of the browser.
sanitize :: String -> TrustedHtml
sanitize = sanitizeWith {}

-- | Like `sanitize`, overriding any subset of `SanitizeOptions` while keeping
-- | protocol-relative URLs blocked and external links marked `noopener noreferrer`.
sanitizeWith :: forall given missing. Row.Union given missing SanitizeOptions => { | given } -> String -> TrustedHtml
sanitizeWith = sanitizeWithImpl

foreign import sanitizeWithImpl :: forall options. { | options } -> String -> TrustedHtml
