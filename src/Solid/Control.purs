-- | Control flow. A branch or row exists only while it's shown. Use
-- | `Solid.Component.setup` in one that needs its own state.
module Solid.Control
  ( when
  , whenElse
  , showMaybe
  , showMaybeElse
  , Match
  , match
  , matchMaybe
  , switch
  , switchElse
  , caseOn
  , forEach
  , forEachElse
  , forEachWithIndex
  , forEachWithIndexElse
  , forEachBy
  , forEachByElse
  , forEachByWithIndex
  , forEachByWithIndexElse
  , forEachUnkeyed
  , forEachUnkeyedElse
  , forEachUnkeyedWithIndex
  , forEachUnkeyedWithIndexElse
  , RepeatOptions
  , repeat
  , repeatWith
  , loading
  , loadingOn
  , await
  , suspend
  , awaitStore
  , suspendStore
  , errored
  , RevealOrder(..)
  , RevealOptions
  , reveal
  , revealWith
  , portal
  , portalTo
  , noHydration
  , hydration
  ) where

import Prelude hiding (when)

import Data.Function.Uncurried (Fn2, Fn3, Fn4, runFn2, runFn3, runFn4)
import Data.Maybe (Maybe(..))
import Data.Nullable (toNullable)
import Effect (Effect)
import Effect.Exception (Error)
import Prim.Row as Row
import Solid.Component (setup)
import Solid.Internal.Equality (eqEquality)
import Solid.Internal.Tracked (Accessor, Async, toAccessor)
import Solid.JSX (JSX, empty, fragment, reactive)
import Solid.Reactivity (createMemoWith)
import Solid.Store (AsyncStore, Store)
import Unsafe.Coerce (unsafeCoerce)
import Web.DOM.Element (Element)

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

-- | A branch inside `switch` / `switchElse`.
foreign import data Match :: Type

match :: Accessor Boolean -> JSX -> Match
match condition content = runFn2 matchImpl condition (const content)

matchMaybe :: forall a. Accessor (Maybe a) -> (Accessor a -> JSX) -> Match
matchMaybe value render =
  runFn2 matchImpl (toNullable <<< map { just: _ } <$> value) (render <<< map _.just)

-- | Renders the first matching branch, or nothing if none match.
switch :: Array Match -> JSX
switch branches = switchElse branches empty

-- | Renders the first matching branch, or `fallback` if none match.
switchElse :: Array Match -> JSX -> JSX
switchElse = runFn2 switchImpl

foreign import matchImpl :: forall when a. Fn2 (Accessor when) (Accessor a -> JSX) Match
foreign import switchImpl :: Fn2 (Array Match) JSX JSX

-- | Creates a branch for the key of `value`, and a new one only when the key
-- | changes. Read the fields that change from the accessor.
caseOn :: forall a k. Eq k => (a -> k) -> Accessor a -> (k -> Accessor a -> JSX) -> JSX
caseOn toKey value render = setup do
  key <- createMemoWith { equals: eqEquality } (toKey <$> value)
  pure $ reactive (key <#> \current -> render current value)

-- | A row per item, matched by reference: for primitives and store items. A
-- | rebuilt record gets a new row; use `forEachBy` for those.
forEach :: forall a. Accessor (Array a) -> (a -> JSX) -> JSX
forEach items render = forEachElse items render empty

-- | Like `forEach`, showing `fallback` when the array is empty.
forEachElse :: forall a. Accessor (Array a) -> (a -> JSX) -> JSX -> JSX
forEachElse items render fallback = runFn4 forImpl (unsafeCoerce true) items fallback (\item _ -> render item)

-- | Like `forEach`, also passing each row's reactive index.
forEachWithIndex :: forall a. Accessor (Array a) -> (a -> Accessor Int -> JSX) -> JSX
forEachWithIndex items render = forEachWithIndexElse items render empty

-- | Like `forEachWithIndex`, showing `fallback` when the array is empty.
forEachWithIndexElse :: forall a. Accessor (Array a) -> (a -> Accessor Int -> JSX) -> JSX -> JSX
forEachWithIndexElse items render fallback = runFn4 forImpl (unsafeCoerce true) items fallback render

-- | A row per key. The accessor has the row's current item.
forEachBy :: forall a k. (a -> k) -> Accessor (Array a) -> (Accessor a -> JSX) -> JSX
forEachBy key items render = forEachByElse key items render empty

-- | Like `forEachBy`, showing `fallback` when the array is empty.
forEachByElse :: forall a k. (a -> k) -> Accessor (Array a) -> (Accessor a -> JSX) -> JSX -> JSX
forEachByElse key items render fallback = runFn4 forImpl (unsafeCoerce key) items fallback (\item _ -> render item)

-- | Like `forEachBy`, also passing each row's reactive index.
forEachByWithIndex :: forall a k. (a -> k) -> Accessor (Array a) -> (Accessor a -> Accessor Int -> JSX) -> JSX
forEachByWithIndex key items render = forEachByWithIndexElse key items render empty

-- | Like `forEachByWithIndex`, showing `fallback` when the array is empty.
forEachByWithIndexElse :: forall a k. (a -> k) -> Accessor (Array a) -> (Accessor a -> Accessor Int -> JSX) -> JSX -> JSX
forEachByWithIndexElse key items render fallback = runFn4 forImpl (unsafeCoerce key) items fallback render

-- | A row per position. The accessor has the current item there.
forEachUnkeyed :: forall a. Accessor (Array a) -> (Accessor a -> JSX) -> JSX
forEachUnkeyed items render = forEachUnkeyedElse items render empty

-- | Like `forEachUnkeyed`, showing `fallback` when the array is empty.
forEachUnkeyedElse :: forall a. Accessor (Array a) -> (Accessor a -> JSX) -> JSX -> JSX
forEachUnkeyedElse items render fallback = runFn4 forImpl (unsafeCoerce false) items fallback (\item _ -> render item)

-- | Like `forEachUnkeyed`, also passing each row's fixed position index.
forEachUnkeyedWithIndex :: forall a. Accessor (Array a) -> (Accessor a -> Int -> JSX) -> JSX
forEachUnkeyedWithIndex items render = forEachUnkeyedWithIndexElse items render empty

-- | Like `forEachUnkeyedWithIndex`, showing `fallback` when the array is empty.
forEachUnkeyedWithIndexElse :: forall a. Accessor (Array a) -> (Accessor a -> Int -> JSX) -> JSX -> JSX
forEachUnkeyedWithIndexElse items render fallback = runFn4 forImpl (unsafeCoerce false) items fallback render

-- | Solid's `keyed` prop: `true`, `false` or a key function.
foreign import data Keyed :: Type

foreign import forImpl :: forall a row index. Fn4 Keyed (Accessor (Array a)) JSX (row -> index -> JSX) JSX

type RepeatOptions =
  ( from :: Int
  , fallback :: JSX
  )

-- | Renders the indices from `0` to `count - 1`.
repeat :: Accessor Int -> (Int -> JSX) -> JSX
repeat = repeatWith {}

-- | Takes any subset of `RepeatOptions`.
repeatWith :: forall given missing. Row.Union given missing RepeatOptions => { | given } -> Accessor Int -> (Int -> JSX) -> JSX
repeatWith = runFn3 repeatImpl

foreign import repeatImpl :: forall options. Fn3 { | options } (Accessor Int) (Int -> JSX) JSX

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
awaitStore fallback source render = loading fallback (suspendStore source render)

-- | Shows an async store under the nearest `loading`.
suspendStore :: forall s. AsyncStore s -> (Store s -> JSX) -> JSX
suspendStore source render = whenElse (ready source) (render (unsafeCoerce source)) empty

foreign import ready :: forall s. AsyncStore s -> Accessor Boolean

-- | The effect retries `content`.
errored :: (Accessor Error -> Effect Unit -> JSX) -> JSX -> JSX
errored = runFn2 erroredImpl

foreign import erroredImpl :: Fn2 (Accessor Error -> Effect Unit -> JSX) JSX JSX

data RevealOrder = Sequential | Together | Natural

type RevealOptions =
  ( -- | In `Sequential` mode, hides tail fallbacks past the frontier.
    collapsed :: Boolean
  )

-- | The order in which sibling `loading` boundaries show their content.
reveal :: RevealOrder -> Array JSX -> JSX
reveal = revealWith {}

-- | Takes any subset of `RevealOptions`.
revealWith :: forall given missing. Row.Union given missing RevealOptions => { | given } -> RevealOrder -> Array JSX -> JSX
revealWith options order children = runFn3 revealImpl options name (fragment children)
  where
  name = case order of
    Sequential -> "sequential"
    Together -> "together"
    Natural -> "natural"

foreign import revealImpl :: forall options. Fn3 { | options } String JSX JSX

-- | Renders into `document.body`, in the browser only.
foreign import portal :: JSX -> JSX

-- | Renders into `mount`, in the browser only.
portalTo :: Element -> JSX -> JSX
portalTo = runFn2 portalToImpl

foreign import portalToImpl :: Fn2 Element JSX JSX

-- | Server-rendered content that isn't hydrated.
foreign import noHydration :: JSX -> JSX

-- | Hydrates content inside `noHydration`.
foreign import hydration :: JSX -> JSX
