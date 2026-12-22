-- | Control flow. A branch or row exists only while it's shown. Use
-- | `Solid.Component.setup` in one that needs its own state.
module Solid.Control
  ( when
  , whenElse
  , showMaybe
  , showMaybeElse
  , caseOn
  , forEach
  , forEachBy
  , forEachUnkeyed
  , repeat
  , loading
  , loadingOn
  , await
  , suspend
  , awaitStore
  , errored
  , RevealOrder(..)
  , reveal
  , portal
  , noHydration
  , hydration
  ) where

import Prelude hiding (when)

import Data.Function.Uncurried (Fn2, Fn3, runFn2, runFn3)
import Data.Maybe (Maybe(..))
import Data.Nullable (toNullable)
import Effect (Effect)
import Effect.Exception (Error)
import Solid.Component (setup)
import Solid.Internal.Equality (eqEquality)
import Solid.Internal.Tracked (Accessor, Async, toAccessor)
import Solid.JSX (JSX, empty, fragment, reactive)
import Solid.Reactivity (createMemoWith)
import Solid.Store (AsyncStore, Store)
import Unsafe.Coerce (unsafeCoerce)

when :: Accessor Boolean -> JSX -> JSX
when condition content = whenElse condition content empty

whenElse :: Accessor Boolean -> JSX -> JSX -> JSX
whenElse condition content fallback = runFn3 showImpl condition fallback (const content)

-- | The branch is created once and reads the current value from the accessor.
showMaybe :: forall a. Accessor (Maybe a) -> (Accessor a -> JSX) -> JSX
showMaybe value render = showMaybeElse value render empty

showMaybeElse :: forall a. Accessor (Maybe a) -> (Accessor a -> JSX) -> JSX -> JSX
showMaybeElse value render fallback =
  -- In a record, because Solid hides falsy values such as `0`.
  runFn3 showImpl (toNullable <<< map { just: _ } <$> value) fallback (render <<< map _.just)

-- | Shows `content` while `when` is truthy, passing it that value.
foreign import showImpl :: forall when a. Fn3 (Accessor when) JSX (Accessor a -> JSX) JSX

-- | Creates a branch for the key of `value`, and a new one only when the key
-- | changes. Read the fields that change from the accessor.
caseOn :: forall a k. Eq k => (a -> k) -> Accessor a -> (k -> Accessor a -> JSX) -> JSX
caseOn toKey value render = setup do
  key <- createMemoWith { equals: eqEquality } (toKey <$> value)
  pure $ reactive (key <#> \current -> render current value)

-- | A row per item, matched by reference: for primitives and store items. A
-- | rebuilt record gets a new row; use `forEachBy` for those.
forEach :: forall a. Accessor (Array a) -> (a -> JSX) -> JSX
forEach items = runFn3 forImpl (unsafeCoerce true) items

-- | A row per key. The accessor has the row's current item.
forEachBy :: forall a k. (a -> k) -> Accessor (Array a) -> (Accessor a -> JSX) -> JSX
forEachBy key items = runFn3 forImpl (unsafeCoerce key) items

-- | A row per position. The accessor has the current item there.
forEachUnkeyed :: forall a. Accessor (Array a) -> (Accessor a -> JSX) -> JSX
forEachUnkeyed items = runFn3 forImpl (unsafeCoerce false) items

-- | Solid's `keyed` prop: `true`, `false` or a key function.
foreign import data Keyed :: Type

foreign import forImpl :: forall a row. Fn3 Keyed (Accessor (Array a)) (row -> JSX) JSX

-- | Renders the indices from `0` to `count - 1`.
repeat :: Accessor Int -> (Int -> JSX) -> JSX
repeat = runFn2 repeatImpl

foreign import repeatImpl :: Fn2 (Accessor Int) (Int -> JSX) JSX

-- | Shows `fallback` until the async values `content` reads have loaded. Later
-- | changes keep the current content (see `Solid.Async.isPending`).
loading :: JSX -> JSX -> JSX
loading = runFn3 loadingImpl (pure unit)

-- | Shows `fallback` again whenever `key` changes.
loadingOn :: forall a. Accessor a -> JSX -> JSX -> JSX
loadingOn = runFn3 loadingImpl

foreign import loadingImpl :: forall a. Fn3 (Accessor a) JSX JSX JSX

-- | Shows an async value under a `loading` of its own.
await :: forall a. JSX -> Async a -> (Accessor a -> JSX) -> JSX
await fallback source = loading fallback <<< suspend source

-- | Shows an async value under the nearest `loading`.
suspend :: forall a. Async a -> (Accessor a -> JSX) -> JSX
suspend source = showMaybe (Just <$> toAccessor source)

awaitStore :: forall s. JSX -> AsyncStore s -> (Store s -> JSX) -> JSX
awaitStore fallback source render = loading fallback (whenElse (ready source) (render (unsafeCoerce source)) empty)

foreign import ready :: forall s. AsyncStore s -> Accessor Boolean

-- | The effect retries `content`.
errored :: (Accessor Error -> Effect Unit -> JSX) -> JSX -> JSX
errored = runFn2 erroredImpl

foreign import erroredImpl :: Fn2 (Accessor Error -> Effect Unit -> JSX) JSX JSX

data RevealOrder = Sequential | Together | Natural

-- | The order in which sibling `loading` boundaries show their content.
reveal :: RevealOrder -> Array JSX -> JSX
reveal order children = runFn2 revealImpl name (fragment children)
  where
  name = case order of
    Sequential -> "sequential"
    Together -> "together"
    Natural -> "natural"

foreign import revealImpl :: Fn2 String JSX JSX

-- | Renders into `document.body`, in the browser only.
foreign import portal :: JSX -> JSX

-- | Server-rendered content that isn't hydrated.
foreign import noHydration :: JSX -> JSX

-- | Hydrates content inside `noHydration`.
foreign import hydration :: JSX -> JSX
