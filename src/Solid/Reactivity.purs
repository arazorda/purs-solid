-- | Memos, effects and scheduling. Effects have a tracked, pure compute phase
-- | (`Accessor` or `Async`) and an untracked apply phase in `Sink` whose
-- | cleanup runs before the next apply and on disposal.
module Solid.Reactivity
  ( module Exports
  , MemoWriter
  , setMemo
  , deriveMemo
  , observeMemo
  , liftTracked
  , createMemo
  , createMemoWith
  , createWritableMemo
  , createWritableMemoWith
  , deriveWritableMemo
  , EffectOptions
  , createEffect
  , createEffect_
  , createEffectWith
  , createRenderEffect
  , createRenderEffect_
  , Reaction
  , createReaction
  , track
  , flush
  , withFlush
  ) where

import Prelude

import Data.Tuple.Nested ((/\), type (/\))
import Effect (Effect)
import Effect.Exception (Error)
import Effect.Uncurried (EffectFn1, EffectFn2, EffectFn3, mkEffectFn1, runEffectFn1, runEffectFn2, runEffectFn3)
import Prim.Row as Row
import Solid.Internal.Diagnostics (monitor)
import Solid.Internal.Memo as Raw
import Solid.Internal.Memo (MemoOptions)
import Solid.Internal.Memo (MemoOptions) as Exports
import Solid.Internal.Tracked (Memo) as Exports
import Solid.Internal.Scope (EventFor, runManaged, Sink(..), Cleanup)
import Solid.Internal.Setup (Owned(..), Setup, SetupFor(..))
import Solid.Internal.Tracked (class Tracked, Accessor, Memo(..), toAccessor)
import Solid.Scope (Managed)
import Solid.Signal (Setter, set)
import Unsafe.Coerce (unsafeCoerce)

-- | Memos stay in the component's rank-2 region, including after mapping.
createMemo :: forall s f a. Tracked f => f a -> Owned s (Memo s f a)
createMemo = createMemoWith {}

createMemoWith
  :: forall s f a given missing
   . Tracked f
  => Row.Union given missing (MemoOptions a)
  => { | given }
  -> f a
  -> Owned s (Memo s f a)
createMemoWith options compute = Owned (Memo <$> Raw.createMemoWith options compute)

-- | Cache a further computation without exposing an unrestricted accessor.
deriveMemo :: forall s f a. Tracked f => Memo s f a -> Owned s (Memo s f a)
deriveMemo (Memo input) = createMemo input

observeMemo :: forall s f a. Tracked f => Memo s f a -> (a -> Managed Unit) -> Owned s Unit
observeMemo (Memo input) = Owned <<< createEffect input

-- | Lift an outer tracked value into a component region to combine with memos.
liftTracked :: forall s f a. Tracked f => f a -> Memo s f a
liftTracked = Memo

newtype MemoWriter (s :: Type) a = MemoWriter (Setter a)

type role MemoWriter nominal nominal

setMemo :: forall s a. MemoWriter s a -> a -> EventFor s Unit
setMemo (MemoWriter setter) = set setter

createWritableMemo :: forall s f a. Tracked f => f a -> Owned s (Memo s f a /\ MemoWriter s a)
createWritableMemo = createWritableMemoWith {}

createWritableMemoWith
  :: forall s f a given missing
   . Tracked f
  => Row.Union given missing (MemoOptions a)
  => { | given }
  -> f a
  -> Owned s (Memo s f a /\ MemoWriter s a)
createWritableMemoWith options compute = Owned do
  input /\ setter <- Raw.createWritableMemoWith options compute
  pure (Memo input /\ MemoWriter setter)

-- | Derive a writable memo from another memo in the same region.
deriveWritableMemo :: forall s f a. Tracked f => Memo s f a -> Owned s (Memo s f a /\ MemoWriter s a)
deriveWritableMemo (Memo input) = createWritableMemo input

type EffectOptions =
  ( name :: String
  -- | Skip the apply phase for the initial value; run it on changes only.
  , defer :: Boolean
  -- | Handles compute-phase errors; without it Solid logs them and skips the run.
  , onError :: Error -> Sink Unit
  -- | Queue the first apply like later ones instead of running it during setup.
  , schedule :: Boolean
  , transparent :: Boolean
  )

-- | Runs `apply` with the value of `compute` now (after the current flush) and
-- | whenever it changes. Resources release in reverse order on rerun or disposal.
createEffect :: forall f a. Tracked f => f a -> (a -> Managed Unit) -> Setup Unit
createEffect = createEffectWith {}

createEffect_ :: forall f a. Tracked f => f a -> (a -> Sink Unit) -> Setup Unit
createEffect_ compute apply = Setup do
  observed <- monitor {} "createEffect" (toAccessor compute) (mkEffectFn1 \value -> case apply value of Sink run -> unsafeCoerce run)
  runEffectFn3 createEffectImpl {} observed.compute observed.apply

-- | Takes any subset of `EffectOptions`.
createEffectWith
  :: forall f a given missing
   . Tracked f
  => Row.Union given missing EffectOptions
  => { | given }
  -> f a
  -> (a -> Managed Unit)
  -> Setup Unit
createEffectWith options compute apply = Setup do
  observed <- monitor options "createEffect" (toAccessor compute) (mkEffectFn1 (runManaged <<< apply))
  runEffectFn3 createEffectImpl options observed.compute observed.apply

foreign import createEffectImpl
  :: forall options a
   . EffectFn3 { | options } (Accessor a) (EffectFn1 a (Cleanup Unit)) Unit

-- | Like `createEffect`, but the apply phase runs synchronously during
-- | rendering, before the DOM is committed.
createRenderEffect :: forall f a. Tracked f => f a -> (a -> Managed Unit) -> Setup Unit
createRenderEffect compute apply = Setup do
  observed <- monitor {} "createRenderEffect" (toAccessor compute) (mkEffectFn1 (runManaged <<< apply))
  runEffectFn2 createRenderEffectImpl observed.compute observed.apply

createRenderEffect_ :: forall f a. Tracked f => f a -> (a -> Sink Unit) -> Setup Unit
createRenderEffect_ compute apply = Setup do
  observed <- monitor {} "createRenderEffect" (toAccessor compute) (mkEffectFn1 \value -> case apply value of Sink run -> unsafeCoerce run)
  runEffectFn2 createRenderEffectImpl observed.compute observed.apply

foreign import createRenderEffectImpl
  :: forall a
   . EffectFn2 (Accessor a) (EffectFn1 a (Cleanup Unit)) Unit

-- | A reaction runs its handler once, the next time anything read by the
-- | last `track` changes.
foreign import data Reaction :: Type

createReaction :: Sink Unit -> Setup Reaction
createReaction (Sink onInvalidate) = Setup (runEffectFn1 createReactionImpl onInvalidate)

foreign import createReactionImpl :: EffectFn1 (Effect Unit) Reaction

-- | Reads `accessor` under the reaction, recording its dependencies.
track :: forall f a. Tracked f => Reaction -> f a -> Effect Unit
track reaction value = runEffectFn2 trackImpl reaction (toAccessor value)

foreign import trackImpl :: forall a. EffectFn2 Reaction (Accessor a) Unit

-- | Applies pending writes now instead of at the next microtask.
foreign import flush :: Effect Unit

-- | Runs `action` and applies the writes it made before returning.
withFlush :: forall a. Effect a -> Effect a
withFlush action = runEffectFn1 withFlushImpl action

foreign import withFlushImpl :: forall a. EffectFn1 (Effect a) a
