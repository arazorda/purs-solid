-- | Request-local inputs shared by SSR and hydration. Only application
-- | components can read them. Use `flag @"premium"` for a declared flag.
module Solid.Render (module Exports, now, locale, timeZone, seed, flag) where

import Prelude
import Data.Symbol (class IsSymbol)
import Prim.Row as Row
import Record as Record
import Solid.Internal.Render (AppSetup, inputs)
import Solid.Internal.Render (Inputs, capture, inputs) as Exports
import Type.Proxy (Proxy(..))

now :: forall flags. AppSetup flags String
now = _.now <$> inputs

locale :: forall flags. AppSetup flags String
locale = _.locale <$> inputs

timeZone :: forall flags. AppSetup flags String
timeZone = _.timeZone <$> inputs

seed :: forall flags. AppSetup flags Int
seed = _.seed <$> inputs

flag :: forall @name flags rest. IsSymbol name => Row.Cons name Boolean rest flags => AppSetup flags Boolean
flag = Record.get (Proxy :: Proxy name) <<< _.flags <$> inputs
