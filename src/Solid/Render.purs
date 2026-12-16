-- | Stable, request-local inputs under Solid.Application on both sides of hydration.
module Solid.Render (module Exports, inputs, now, locale, timeZone, seed, flag) where

import Prelude
import Data.Array (elem)
import Solid.Context (useContext)
import Solid.Internal.Render (Inputs, context)
import Solid.Internal.Render (Inputs, capture) as Exports
import Solid.Setup (Setup)

inputs :: Setup Inputs
inputs = useContext context

now :: Setup String
now = _.now <$> inputs

locale :: Setup String
locale = _.locale <$> inputs

timeZone :: Setup String
timeZone = _.timeZone <$> inputs

seed :: Setup Int
seed = _.seed <$> inputs

flag :: String -> Setup Boolean
flag key = elem key <<< _.flags <$> inputs
