module Solid.Internal.Memo
  ( guardSignal
  , MemoOptions
  , createMemo
  , createMemoWith
  , createWritableMemo
  , createWritableMemoWith
  ) where

import Prelude

import Data.Tuple.Nested ((/\), type (/\))
import Effect.Uncurried (EffectFn2, runEffectFn2)
import Prim.Row as Row
import Solid.Internal.Equality (Equality)
import Solid.Internal.Scope (Sink)
import Solid.Internal.Setup (Setup, SetupFor(..))
import Solid.Internal.Tracked (class Tracked, Accessor, fromAccessor, toAccessor)
import Solid.Signal (Setter, Signal)

guardSignal :: forall a. Signal a -> Setup (Signal a)
guardSignal (get /\ set) = Setup do
  parts <- runEffectFn2 guardSignalImpl get set
  pure (parts.get /\ parts.set)

foreign import guardSignalImpl :: forall a. EffectFn2 (Accessor a) (Setter a) { get :: Accessor a, set :: Setter a }

type MemoOptions a =
  ( name :: String
  , equals :: Equality a
  -- | Defer the first computation until read; dispose when nothing observes it.
  , lazy :: Boolean
  -- | Runs when the last reader stops observing.
  , unobserved :: Sink Unit
  -- | A stable hydration id instead of one from its position.
  , id :: String
  -- | Don't count as an owner level for hydration ids.
  , transparent :: Boolean
  )

-- | Caches a derived accessor: it recomputes only when its dependencies change,
-- | and notifies only when the result changes.
createMemo :: forall f a. Tracked f => f a -> Setup (f a)
createMemo = createMemoWith {}

-- | Takes any subset of `MemoOptions`.
createMemoWith
  :: forall f a given missing
   . Tracked f
  => Row.Union given missing (MemoOptions a)
  => { | given }
  -> f a
  -> Setup (f a)
createMemoWith options compute = Setup (fromAccessor <$> runEffectFn2 createMemoImpl options (toAccessor compute))

foreign import createMemoImpl :: forall options a. EffectFn2 { | options } (Accessor a) (Accessor a)

-- | A signal derived from `compute` that can also be written locally. A write
-- | wins until a dependency of `compute` changes, which re-derives it.
createWritableMemo :: forall f a. Tracked f => f a -> Setup (f a /\ Setter a)
createWritableMemo = createWritableMemoWith {}

-- | Takes any subset of `MemoOptions`.
createWritableMemoWith
  :: forall f a given missing
   . Tracked f
  => Row.Union given missing (MemoOptions a)
  => { | given }
  -> f a
  -> Setup (f a /\ Setter a)
createWritableMemoWith options compute = Setup do
  parts <- runEffectFn2 createWritableMemoImpl options (toAccessor compute)
  pure (fromAccessor parts.get /\ parts.set)

foreign import createWritableMemoImpl
  :: forall options a
   . EffectFn2 { | options } (Accessor a) { get :: Accessor a, set :: Setter a }
