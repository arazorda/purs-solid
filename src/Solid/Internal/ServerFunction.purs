module Solid.Internal.ServerFunction where

import Prelude
import Effect.Aff (Aff)
import Solid.Internal.Serializable (class Serializable)
import Solid.Internal.Reply (Reply)

data QueryMode
data WriteMode
data RetryMode
data ReplyMode

foreign import data Endpoint :: Type -> Type -> Type -> Type

type role Endpoint nominal nominal nominal
type ServerQuery = Endpoint QueryMode
type ServerMutation = Endpoint WriteMode
newtype Attempt a = Attempt { key :: String, input :: a }

derive newtype instance Serializable a => Serializable (Attempt a)
type Retryable a b = Endpoint RetryMode (Attempt a) b
type ServerReply a b = Endpoint ReplyMode a (Reply b)

foreign import checked :: forall mode a b. Endpoint mode a b -> Endpoint mode a b

newtype Read a = Read (Aff a)

derive newtype instance Functor Read
derive newtype instance Apply Read
derive newtype instance Applicative Read
derive newtype instance Bind Read
derive newtype instance Monad Read

runRead :: forall a. Read a -> Aff a
runRead (Read job) = job
