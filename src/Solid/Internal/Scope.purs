module Solid.Internal.Scope where

import Prelude

import Control.Monad.Reader.Trans (ReaderT(..), runReaderT)
import Effect (Effect)
import Effect.Aff (Aff)
import Solid.Internal.Action (Action, liftActionEffect)
import Solid.Internal.Setup (class MonadReactive, Setup, SetupFor(..))
import Effect.Uncurried (EffectFn1, runEffectFn1)

-- Only these contexts can run signal writes. No general lift into a sink.
class Monad m <= CanWrite m where
  write :: forall a. Effect a -> m a

instance CanWrite Effect where
  write = identity

instance CanWrite Action where
  write = liftActionEffect

newtype Sink a = Sink (Effect a)

derive newtype instance Functor Sink
derive newtype instance Apply Sink
derive newtype instance Applicative Sink
derive newtype instance Bind Sink
derive newtype instance Monad Sink

newtype Cleanup a = Cleanup (Effect a)

derive newtype instance Functor Cleanup
derive newtype instance Apply Cleanup
derive newtype instance Applicative Cleanup
derive newtype instance Bind Cleanup
derive newtype instance Monad Cleanup

newtype Load a = Load (Aff a)

derive newtype instance Functor Load
derive newtype instance Apply Load
derive newtype instance Applicative Load
derive newtype instance Bind Load
derive newtype instance Monad Load

-- Only dispatchers can execute this monad. Dispatch itself has no Bind.
data Global
type Event = EventFor Global
newtype EventFor (s :: Type) a = Event (Effect a)

type role EventFor nominal nominal

derive newtype instance Functor (EventFor s)
derive newtype instance Apply (EventFor s)
derive newtype instance Applicative (EventFor s)
derive newtype instance Bind (EventFor s)
derive newtype instance Monad (EventFor s)

instance CanWrite (EventFor s) where
  write = Event

instance MonadReactive (EventFor s) where
  liftReactive = Event

type Dispatch = DispatchFor Global
newtype DispatchFor (s :: Type) = Dispatch (Effect Unit)

type role DispatchFor nominal

data Applying
data Mounted (s :: Type)

type role Mounted nominal

type Register = Effect Unit -> Effect Unit
newtype Managed (phase :: Type) a = Managed (ReaderT Register Effect a)

type role Managed nominal nominal

derive newtype instance Functor (Managed phase)
derive newtype instance Apply (Managed phase)
derive newtype instance Applicative (Managed phase)
derive newtype instance Bind (Managed phase)
derive newtype instance Monad (Managed phase)

instance CanWrite (Managed (Mounted s)) where
  write action = Managed (ReaderT (const action))

registerSettled :: forall s. Managed (Mounted s) Unit -> Setup Unit
registerSettled callback = Setup (runEffectFn1 onSettledImpl (runManaged callback))

foreign import onSettledImpl :: EffectFn1 (Effect (Cleanup Unit)) Unit

runManaged :: forall phase. Managed phase Unit -> Effect (Cleanup Unit)
runManaged (Managed action) = runManagedImpl (runReaderT action)

foreign import runManagedImpl :: (Register -> Effect Unit) -> Effect (Cleanup Unit)
