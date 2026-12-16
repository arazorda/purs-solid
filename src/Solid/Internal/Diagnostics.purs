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

foreign import traceSignal :: forall options get set. Record options -> { get :: get, set :: set } -> Effect { get :: get, set :: set }

foreign import captureCause :: Effect (Effect Unit -> Effect Unit)

foreign import monitor
  :: forall options compute a b
   . Record options
  -> String
  -> compute
  -> EffectFn1 a b
  -> Effect { compute :: compute, apply :: EffectFn1 a b }
