module Solid.Internal.Render where

import Effect (Effect)
import Solid.Context (Context)

type Inputs =
  { now :: String, locale :: String, timeZone :: String, seed :: Int, flags :: Array String }

foreign import context :: Context Inputs
foreign import capture :: Effect Inputs
foreign import valid :: Inputs -> Boolean
