-- | Decode JSON at the point where text enters from JS or local storage.
module Solid.Boundary (parse, stringify, readStorage, writeStorage, readStorageSink, writeStorageSink) where

import Prelude

import Data.Argonaut.Core as Json
import Data.Argonaut.Parser (jsonParser)
import Data.Either (Either(..))
import Data.Maybe (Maybe)
import Data.Nullable (Nullable, toMaybe)
import Data.Traversable (traverse)
import Effect (Effect)
import Effect.Exception (try, message)
import Solid.Codec (Codec, decode, encode)
import Solid.Internal.Scope (Sink(..))

parse :: forall a. Codec a -> String -> Either String a
parse codec input = jsonParser input >>= decode codec

stringify :: forall a. Codec a -> a -> String
stringify codec = Json.stringify <<< encode codec

readStorage :: forall a. Codec a -> String -> Effect (Either String (Maybe a))
readStorage codec key = do
  result <- try (readImpl key)
  pure case result of
    Left err -> Left (message err)
    Right raw -> traverse (parse codec) (toMaybe raw)

writeStorage :: forall a. Codec a -> String -> a -> Effect (Either String Unit)
writeStorage codec key value = do
  result <- try (writeImpl key (stringify codec value))
  pure case result of
    Left err -> Left (message err)
    Right _ -> Right unit

readStorageSink :: forall a. Codec a -> String -> Sink (Either String (Maybe a))
readStorageSink codec key = Sink (readStorage codec key)

writeStorageSink :: forall a. Codec a -> String -> a -> Sink (Either String Unit)
writeStorageSink codec key value = Sink (writeStorage codec key value)

foreign import readImpl :: String -> Effect (Nullable String)
foreign import writeImpl :: String -> String -> Effect Unit
