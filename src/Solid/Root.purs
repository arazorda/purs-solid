-- | A detached graph lives for exactly one call to withRoot. A captured
-- | source, writer or owner can only be used inside its original region.
module Solid.Root
  ( Region
  , Owner
  , Source
  , Writer
  , withRoot
  , owner
  , runWithOwner
  , signal
  , memo
  , watch
  , read
  , write
  , flush
  , onCleanup
  , await
  ) where

import Prelude

import Control.Monad.Reader.Trans (ReaderT(..), runReaderT)
import Data.Maybe (Maybe(..))
import Data.Tuple.Nested (type (/\), (/\))
import Effect (Effect)
import Effect.Aff (Aff, error, throwError)
import Effect.Class (liftEffect)
import Solid.Internal.Owner as O
import Solid.Internal.Root as R
import Solid.Internal.Scope (Load(..))
import Solid.Internal.Setup (Setup)
import Solid.Lifecycle as Lifecycle
import Solid.Internal.Memo as Raw
import Solid.Reactivity as Reactivity
import Solid.Scope (Cleanup, Managed)
import Solid.Signal (Accessor, Setter)
import Solid.Signal as Signal

newtype Region (s :: Type) a = Region (ReaderT O.Owner Aff a)

type role Region nominal nominal

derive newtype instance Functor (Region s)
derive newtype instance Apply (Region s)
derive newtype instance Applicative (Region s)
derive newtype instance Bind (Region s)
derive newtype instance Monad (Region s)

newtype Source (s :: Type) a = Source (Accessor a)

type role Source nominal nominal

derive newtype instance Functor (Source s)
derive newtype instance Apply (Source s)
derive newtype instance Applicative (Source s)
derive newtype instance Bind (Source s)
derive newtype instance Monad (Source s)
derive newtype instance Semigroup a => Semigroup (Source s a)
derive newtype instance Monoid a => Monoid (Source s a)
derive newtype instance HeytingAlgebra a => HeytingAlgebra (Source s a)
derive newtype instance BooleanAlgebra a => BooleanAlgebra (Source s a)

newtype Writer (s :: Type) a = Writer (Setter a)

type role Writer nominal nominal

newtype Owner (s :: Type) = Owner O.Owner

type role Owner nominal

withRoot :: forall a. (forall s. Region s a) -> Aff a
withRoot program = R.withRoot O.getOwner \root ->
  case program of Region run -> runReaderT run root

owner :: forall s. Region s (Owner s)
owner = Region (ReaderT (pure <<< Owner))

runWithOwner :: forall s a. Owner s -> Region s a -> Region s a
runWithOwner (Owner root) (Region run) = Region (ReaderT (const (runReaderT run root)))

under :: forall s a. Setup a -> Region s a
under setup = Region $ ReaderT \root -> do
  result <- liftEffect (O.runWithOwner root setup)
  case result of
    Nothing -> throwError (error "Root was disposed")
    Just value -> pure value

effect :: forall s a. Effect a -> Region s a
effect run = Region (ReaderT (const (liftEffect run)))

signal :: forall s a. a -> Region s (Source s a /\ Writer s a)
signal initial = under do
  source /\ setter <- Signal.createSignal initial
  pure (Source source /\ Writer setter)

memo :: forall s a. Source s a -> Region s (Source s a)
memo (Source input) = Source <$> under (Raw.createMemo input)

watch :: forall s a. Source s a -> (a -> Managed Unit) -> Region s Unit
watch (Source input) apply = under (Reactivity.createEffect input apply)

onCleanup :: forall s. Cleanup Unit -> Region s Unit
onCleanup = under <<< Lifecycle.onCleanup

read :: forall s a. Source s a -> Region s a
read (Source source) = effect (Signal.getCommitted source)

write :: forall s a. Writer s a -> a -> Region s Unit
write (Writer setter) = effect <<< Signal.set setter

flush :: forall s. Region s Unit
flush = effect Reactivity.flush

await :: forall s a. Load a -> Region s a
await (Load run) = Region (ReaderT (const run))
