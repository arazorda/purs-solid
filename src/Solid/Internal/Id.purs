module Solid.Internal.Id (Id, entityId, idValue) where

import Prelude
import Data.Either (Either(..))

newtype Id (entity :: Type) = Id Int

type role Id nominal

derive newtype instance Eq (Id entity)
derive newtype instance Ord (Id entity)
derive newtype instance Show (Id entity)

entityId :: forall @entity. Int -> Either String (Id entity)
entityId n = if n > 0 then Right (Id n) else Left "expected a positive identifier"

idValue :: forall entity. Id entity -> Int
idValue (Id n) = n
