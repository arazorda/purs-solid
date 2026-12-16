module Solid.Internal.Codec (Codec(..)) where

import Data.Argonaut.Core (Json)
import Data.Either (Either)

newtype Codec a = Codec { encode :: a -> Json, decode :: Json -> Either String a }

type role Codec nominal
