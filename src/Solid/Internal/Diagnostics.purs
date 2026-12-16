module Solid.Internal.Diagnostics where

import Prelude
import Effect (Effect)
import Effect.Uncurried (EffectFn1)

type Diagnostic = { code :: String, severity :: String, message :: String }

-- | Starts collecting Solid's diagnostics; the returned effect stops and
-- | returns them.
foreign import collectDiagnostics :: Effect (Effect (Array Diagnostic))

-- | Drops diagnostics with this code from every running collection, e.g.
-- | once a test has checked that it was reported.
foreign import ignoreDiagnostic :: String -> Effect Unit

foreign import monitor :: forall a b. String -> EffectFn1 a b -> EffectFn1 a b
