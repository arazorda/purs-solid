-- | Memos and effects. An effect computes in an `Accessor`, which is tracked,
-- | and acts in an `Effect`, which isn't.
module Solid.Reactivity
  ( MemoOptions
  , createMemo
  , createMemoWith
  , createWritableMemo
  , EffectOptions
  , createEffect
  , createEffect_
  , createEffectWith
  , createRenderEffect
  , flush
  ) where

import Prelude

import Data.Tuple.Nested (type (/\), (/\))
import Effect (Effect)
import Effect.Exception (Error)
import Effect.Uncurried (EffectFn1, EffectFn2, EffectFn3, mkEffectFn1, runEffectFn1, runEffectFn2, runEffectFn3)
import Prim.Row as Row
import Solid.Internal.Equality (Equality)
import Solid.Internal.Setup (Setup(..))
import Solid.Internal.Tracked (class Tracked, Accessor, fromAccessor, toAccessor)
import Solid.Signal (Setter)

type MemoOptions a =
  ( name :: String
  , equals :: Equality a
  , lazy :: Boolean
  , unobserved :: Effect Unit
  )

-- | Caches a derived accessor.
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
createMemoWith options compute = Setup (fromAccessor <$> runEffectFn2 createMemoImpl (toAccessor compute) options)

-- | A memo that can also be written. A write holds until `compute` changes.
createWritableMemo :: forall f a. Tracked f => f a -> Setup (f a /\ Setter a)
createWritableMemo compute = Setup do
  parts <- runEffectFn1 createWritableMemoImpl (toAccessor compute)
  pure (fromAccessor parts.get /\ parts.set)

type EffectOptions =
  ( name :: String
  -- | Skip the first run.
  , defer :: Boolean
  -- | Handles errors thrown by the compute phase.
  , onError :: Error -> Effect Unit
  )

-- | Runs `apply` with the value of `compute` after rendering and whenever it
-- | changes. The returned effect is its cleanup.
createEffect :: forall f a. Tracked f => f a -> (a -> Effect (Effect Unit)) -> Setup Unit
createEffect = createEffectWith {}

-- | `createEffect` without a cleanup.
createEffect_ :: forall f a. Tracked f => f a -> (a -> Effect Unit) -> Setup Unit
createEffect_ compute apply = createEffect compute \value -> apply value $> pure unit

-- | Takes any subset of `EffectOptions`.
createEffectWith
  :: forall f a given missing
   . Tracked f
  => Row.Union given missing EffectOptions
  => { | given }
  -> f a
  -> (a -> Effect (Effect Unit))
  -> Setup Unit
createEffectWith options compute apply =
  Setup (runEffectFn3 createEffectImpl options (toAccessor compute) (mkEffectFn1 apply))

-- | Like `createEffect`, but runs while rendering, before the DOM is attached.
createRenderEffect :: forall f a. Tracked f => f a -> (a -> Effect (Effect Unit)) -> Setup Unit
createRenderEffect compute apply =
  Setup (runEffectFn2 createRenderEffectImpl (toAccessor compute) (mkEffectFn1 apply))

-- | Applies pending writes now instead of in the next microtask.
foreign import flush :: Effect Unit

foreign import createMemoImpl :: forall options a. EffectFn2 (Accessor a) { | options } (Accessor a)
foreign import createWritableMemoImpl :: forall a. EffectFn1 (Accessor a) { get :: Accessor a, set :: Setter a }
foreign import createEffectImpl :: forall options a. EffectFn3 { | options } (Accessor a) (EffectFn1 a (Effect Unit)) Unit
foreign import createRenderEffectImpl :: forall a. EffectFn2 (Accessor a) (EffectFn1 a (Effect Unit)) Unit
