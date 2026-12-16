module Solid.Internal.Codec (Codec(..), DecodeError, Segment(..), problem, at, describe) where

import Prelude

import Data.Argonaut.Core (Json)
import Data.Array (cons)
import Data.Either (Either)
import Data.Foldable (foldMap)

data Segment = Field String | Index Int

derive instance Eq Segment
instance Show Segment where
  show (Field key) = key <> ": "
  show (Index i) = "[" <> show i <> "] "

type DecodeError = { path :: Array Segment, message :: String }

problem :: String -> DecodeError
problem message = { path: [], message }

at :: Segment -> DecodeError -> DecodeError
at part err = err { path = cons part err.path }

describe :: DecodeError -> String
describe err = foldMap show err.path <> err.message

newtype Codec a = Codec { encode :: a -> Json, decode :: Json -> Either DecodeError a }

type role Codec nominal
