-- | Signals: the writable sources of the reactive graph. `map` / `do` on an
-- | `Accessor` build derived accessors that recompute when read (cache them
-- | with `Solid.Reactivity.createMemo`). Writes are batched until the next flush.
-- | Values that may not have loaded yet are `Async` instead, and can't be read
-- | directly.
module Solid.Signal
  ( Setter
  , toAsync
  , Signal
  , module Exports
  , SignalOptions
  , createSignal
  , createSignalWith
  , createSignalFrom
  , getCommitted
  , Binding
  , createBinding
  , bindingValue
  , bindingSetter
  , customBinding
  , set
  , modify
  , modify_
  ) where

import Prelude

import Data.Tuple.Nested ((/\), type (/\))
import Effect (Effect)
import Effect.Uncurried (EffectFn2, runEffectFn2)
import Prim.Row as Row
import Solid.Internal.Equality (Equality)
import Solid.Internal.Equality (Equality, alwaysNotify, customEquals, eqEquality) as Exports
import Solid.Internal.Scope (class CanWrite, Sink, write)
import Solid.Internal.Scope (class CanWrite) as Exports
import Solid.Internal.Setup (class MonadReactive, Setup(..), liftReactive)
import Solid.Internal.Tracked (Accessor, Async, fromAccessor, initialImpl)
import Solid.Internal.Tracked (class Tracked, Accessor, Async) as Exports

foreign import data Setter :: Type -> Type

type Signal a = Accessor a /\ Setter a

-- | An `Async` from a value that is always ready, e.g. to combine it with
-- | async values in a `do` block.
toAsync :: forall a. Accessor a -> Async a
toAsync = fromAccessor

type SignalOptions a =
  ( name :: String
  , equals :: Equality a
  , unobserved :: Sink Unit
  )

-- | Works in `Effect` or `Setup`; signals need no disposal.
createSignal :: forall m a. MonadReactive m => a -> m (Signal a)
createSignal = createSignalWith {}

-- | Takes any subset of `SignalOptions`.
createSignalWith
  :: forall m a given missing
   . MonadReactive m
  => Row.Union given missing (SignalOptions a)
  => { | given }
  -> a
  -> m (Signal a)
createSignalWith options initial = liftReactive do
  parts <- runEffectFn2 createSignalImpl options initial
  pure (parts.get /\ parts.set)

foreign import createSignalImpl
  :: forall options a
   . EffectFn2 { | options } a { get :: Accessor a, set :: Setter a }

-- | The last committed snapshot. Pending writes are visible after a flush.
-- | Use modify to compute and return the newest value in a batch.
foreign import getCommitted :: forall a. Accessor a -> Effect a

-- | The read and write sides of one input. Only customBinding mixes sources.
newtype Binding a = Binding (Signal a)

type role Binding nominal

createBinding :: forall m a. MonadReactive m => a -> m (Binding a)
createBinding = map Binding <<< createSignal

customBinding :: forall a. Accessor a -> Setter a -> Binding a
customBinding read setter = Binding (read /\ setter)

bindingValue :: forall a. Binding a -> Accessor a
bindingValue (Binding (read /\ _)) = read

bindingSetter :: forall a. Binding a -> Setter a
bindingSetter (Binding (_ /\ setter)) = setter

-- | Writes a value. Visible to reads after the next flush.
set :: forall m a. CanWrite m => Setter a -> a -> m Unit
set setter value = write (runEffectFn2 setImpl setter value)

foreign import setImpl :: forall a. EffectFn2 (Setter a) a Unit

-- | Updates the value from its latest (possibly not yet flushed) value and
-- | returns the value written.
modify :: forall m a. CanWrite m => Setter a -> (a -> a) -> m a
modify setter update = write (runEffectFn2 modifyImpl setter update)

modify_ :: forall m a. CanWrite m => Setter a -> (a -> a) -> m Unit
modify_ setter update = void (modify setter update)

foreign import modifyImpl :: forall a. EffectFn2 (Setter a) (a -> a) a

-- | Seed independent writable state once. For a value that follows changes,
-- | use createWritableMemo instead.
createSignalFrom :: forall a. Accessor a -> Setup (Signal a)
createSignalFrom source = Setup (initialImpl source) >>= createSignal
