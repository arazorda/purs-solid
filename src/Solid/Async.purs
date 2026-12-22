-- | Async values in the reactive graph.
module Solid.Async
  ( AsyncOptions
  , AsyncSsr
  , onClient
  , serialized
  , module Exports
  , createAsync
  , createAsyncWith
  , createAsyncWithInitial
  , createDeferred
  , createDeferredWith
  , awaited
  , isPending
  , latest
  , resolve
  , UntilOptions
  , until
  , untilWith
  , untilJust
  , ownedPromise
  ) where

import Prelude

import Control.Promise (Promise, fromAff, toAffE)
import Data.Argonaut.Core (Json)
import Data.Maybe (Maybe)
import Data.Nullable (Nullable, notNull, null, toNullable)
import Data.Tuple.Nested (type (/\), (/\))
import Effect (Effect)
import Effect.Aff (Aff, error, joinFiber, killFiber, launchAff_, launchSuspendedAff)
import Effect.Uncurried (EffectFn1, EffectFn2, runEffectFn1, runEffectFn2)
import Prim.Row as Row
import Solid.Internal.Equality (Equality)
import Solid.Internal.Serializable (class Serializable, Server, decodeEffect, encode)
import Solid.Internal.Serializable (class Serializable) as Exports
import Solid.Internal.Setup (Setup(..), runSetup)
import Solid.Internal.Tracked (class Tracked, Accessor, Async(..), fromAccessor, toAccessor)
import Solid.Setup (onCleanup)
import Solid.Signal (get)
import Unsafe.Coerce (unsafeCoerce)
import Web.Fetch.AbortController (AbortSignal)

type AsyncOptions a =
  ( name :: String
  , equals :: Equality a
  -- | Where a server-rendered page loads the value. `onClient` by default.
  , ssr :: AsyncSsr a
  -- | Hold back the streamed page until the value is ready.
  , deferStream :: Boolean
  )

newtype AsyncSsr a = AsyncSsr { encode :: a -> Json, decode :: Nullable (Json -> Effect a) }

-- | Load in the browser; the server renders the loading fallback.
onClient :: forall a. AsyncSsr a
onClient = AsyncSsr { encode: unsafeCoerce, decode: null }

-- | Load on the server and send the value with the page.
serialized :: forall a. Serializable Server a => AsyncSsr a
serialized = AsyncSsr { encode: encode @Server, decode: notNull (decodeEffect @Server) }

-- | Loads a value. Read dependencies in the accessor: when one changes, the
-- | running `Aff` is killed and the new one starts. The effect reloads it.
createAsync :: forall a. Accessor (Aff a) -> Setup (Async a /\ Effect Unit)
createAsync = createAsyncWith {}

-- | Takes any subset of `AsyncOptions`.
createAsyncWith
  :: forall a given missing
   . Row.Union given missing (AsyncOptions a)
  => { | given }
  -> Accessor (Aff a)
  -> Setup (Async a /\ Effect Unit)
createAsyncWith options compute = Setup do
  parts <- runEffectFn2 createAsyncImpl { onClient, options, deferred: false } \toJson ->
    get compute >>= ownedPromise <<< map toJson
  pure (Async parts.value /\ parts.refresh)

-- | Like `createAsync`, starting with `initial` until the first load settles so
-- | readers never suspend to a `loading` boundary.
createAsyncWithInitial
  :: forall a given missing
   . Row.Union given missing (AsyncOptions a)
  => { | given }
  -> a
  -> Accessor (Aff a)
  -> Setup (Accessor a /\ Effect Unit)
createAsyncWithInitial options initial compute = Setup do
  parts <- runEffectFn2 createAsyncInitialImpl { onClient, options, initial } \toJson ->
    get compute >>= ownedPromise <<< map toJson
  pure (parts.value /\ parts.refresh)

-- | An async memo that lags rather than holds: after its first load, refetches
-- | keep showing the previous value (`isPending` flips) without holding other
-- | updates on the screen.
createDeferred :: forall a. Accessor (Aff a) -> Setup (Async a /\ Effect Unit)
createDeferred = createDeferredWith {}

-- | Takes any subset of `AsyncOptions`.
createDeferredWith
  :: forall a given missing
   . Row.Union given missing (AsyncOptions a)
  => { | given }
  -> Accessor (Aff a)
  -> Setup (Async a /\ Effect Unit)
createDeferredWith options compute = Setup do
  parts <- runEffectFn2 createAsyncImpl { onClient, options, deferred: true } \toJson ->
    get compute >>= ownedPromise <<< map toJson
  pure (Async parts.value /\ parts.refresh)

foreign import createAsyncImpl
  :: forall options a
   . EffectFn2
       { onClient :: AsyncSsr a, options :: { | options }, deferred :: Boolean }
       ((a -> Json) -> Effect (Promise Json))
       { value :: Accessor a, refresh :: Effect Unit }

foreign import createAsyncInitialImpl
  :: forall options a
   . EffectFn2
       { onClient :: AsyncSsr a, options :: { | options }, initial :: a }
       ((a -> Json) -> Effect (Promise Json))
       { value :: Accessor a, refresh :: Effect Unit }

-- | For work that depends on another async value:
-- | `createAsync (awaited user <#> \{ id } -> loadPosts id)`. Elsewhere nothing
-- | makes sure that a `loading` surrounds the read.
awaited :: forall a. Async a -> Accessor a
awaited = toAccessor

-- | The fiber is killed when the surrounding computation re-runs. It starts
-- | inside the promise's constructor, because Solid stubs that while hydrating to
-- | track a computation without loading anything.
ownedPromise :: forall a. Aff a -> Effect (Promise a)
ownedPromise aff = do
  fiber <- launchSuspendedAff aff
  runSetup $ onCleanup $ launchAff_ $ killFiber (error "purs-solid: superseded") fiber
  fromAff (joinFiber fiber)

-- | `true` while a new value is loading and the old one is still shown.
isPending :: forall f a. Tracked f => f a -> f Boolean
isPending = fromAccessor <<< isPendingImpl <<< toAccessor

foreign import isPendingImpl :: forall a. Accessor a -> Accessor Boolean

-- | The value being loaded where there is one, instead of the one shown.
latest :: forall f a. Tracked f => f a -> f a
latest = fromAccessor <<< latestImpl <<< toAccessor

foreign import latestImpl :: forall a. Accessor a -> Accessor a

-- | Waits for the first settled value.
resolve :: forall f a. Tracked f => f a -> Aff a
resolve = toAffE <<< runEffectFn1 resolveImpl <<< toAccessor

foreign import resolveImpl :: forall a. EffectFn1 (Accessor a) (Promise a)

type UntilOptions =
  ( timeout :: Int
  , signal :: AbortSignal
  )

-- | Waits until the reactive predicate becomes `true`.
until :: forall f. Tracked f => f Boolean -> Aff Unit
until = untilWith {}

-- | Takes any subset of `UntilOptions`.
untilWith :: forall f given missing. Tracked f => Row.Union given missing UntilOptions => { | given } -> f Boolean -> Aff Unit
untilWith options predicate = void $ toAffE $ runEffectFn2 untilImpl options (toAccessor predicate)

-- | Waits until the reactive `Maybe` becomes `Just a`, returning `a`.
untilJust :: forall f a given missing. Tracked f => Row.Union given missing UntilOptions => { | given } -> f (Maybe a) -> Aff a
untilJust options source =
  _.just <$> toAffE (runEffectFn2 untilImpl options (toNullable <<< map { just: _ } <$> toAccessor source))

foreign import untilImpl :: forall options a b. EffectFn2 { | options } (Accessor a) (Promise b)
