module Solid.Internal.Render where

import Prelude

import Control.Monad.Reader.Trans (ReaderT(..), runReaderT)
import Effect (Effect)
import Solid.Internal.Setup (class MonadReactive, Setup, liftReactive)

type Inputs flags =
  { now :: String, locale :: String, timeZone :: String, seed :: Int, flags :: Record flags }

-- No ambient context lookup. Each application root supplies the validated snapshot.
newtype AppSetup flags a = AppSetup (ReaderT (Inputs flags) Setup a)

type role AppSetup nominal nominal

derive newtype instance Functor (AppSetup flags)
derive newtype instance Apply (AppSetup flags)
derive newtype instance Applicative (AppSetup flags)
derive newtype instance Bind (AppSetup flags)
derive newtype instance Monad (AppSetup flags)

instance MonadReactive (AppSetup flags) where
  liftReactive = setup <<< liftReactive

setup :: forall flags a. Setup a -> AppSetup flags a
setup = AppSetup <<< ReaderT <<< const

run :: forall flags a. Inputs flags -> AppSetup flags a -> Setup a
run snapshot (AppSetup work) = runReaderT work snapshot

inputs :: forall flags. AppSetup flags (Inputs flags)
inputs = AppSetup (ReaderT pure)

foreign import capture :: forall flags. Record flags -> Effect (Inputs flags)
foreign import valid :: forall flags. Inputs flags -> Boolean
