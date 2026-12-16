-- | Async values in the reactive graph. In `createAsync`, read dependencies in
-- | the tracked `Accessor` layer. The `Load` is cancelled when a
-- | dependency changes. Values load on the client unless `ssr` is `serialized`
-- | or `withCodec`.
module Solid.Async
  ( AsyncOptions
  , AsyncSsr
  , onClient
  , serialized
  , withCodec
  , module Exports
  , delay
  , fail
  , tryLoad
  , perform
  , onLoad
  , createAsync
  , createAsyncWith
  , createAsyncFrom
  , createAsyncFromWith
  , class AsyncResult
  , class AsyncResultList
  , Refresh
  , refresh
  , refreshAff
  , isPending
  , latest
  , resolve
  , UntilOptions
  , until
  , untilWith
  ) where

import Prelude

import Data.Argonaut.Core (Json)
import Data.Either (Either(..), either)
import Data.Maybe (Maybe)
import Data.Nullable (Nullable, notNull, null, toNullable)
import Data.Tuple.Nested ((/\), type (/\))
import Effect (Effect)
import Effect.Aff (Aff, Milliseconds, effectCanceler, makeAff)
import Effect.Aff as Aff
import Effect.Class (liftEffect)
import Effect.Exception (Error)
import Effect.Uncurried (EffectFn1, EffectFn3, EffectFn4, mkEffectFn1, runEffectFn1, runEffectFn3, runEffectFn4)
import Prim.Row as Row
import Prim.RowList (class RowToList, RowList)
import Prim.RowList as RL
import Solid.Codec as Codec
import Solid.Internal.Aff (AffPromise, affPromise)
import Solid.Internal.Equality (Equality)
import Solid.Internal.Scope (class CanWrite, write, Sink(..), Load(..))
import Solid.Internal.Scope (Load) as Exports
import Solid.Internal.Serializable (codec) as Wire
import Solid.Internal.Serializable (class Serializable)
import Solid.Internal.Serializable (class Serializable) as Exports
import Solid.Internal.Setup (Setup, SetupFor(..))
import Solid.Internal.Tracked (class Tracked, Accessor, Async, fromAccessor, toAccessor)

-- | A cancellable delay, with no access to reactive state.
delay :: Milliseconds -> Load Unit
delay = Load <<< Aff.delay

-- | Fail a `Load` with an error.
fail :: forall a. Error -> Load a
fail = Load <<< Aff.throwError

-- | Catch a failure inside a `Load` as `Either Error a`.
tryLoad :: forall a. Load a -> Load (Either Error a)
tryLoad (Load work) = Load (Aff.try work)

-- | Run a non-reactive `Sink` action inside a `Load`.
perform :: forall a. Sink a -> Load a
perform (Sink work) = Load (liftEffect work)

-- | Observe each actual load. Hydrating a serialized value skips this hook.
onLoad :: forall a. Sink Unit -> Load a -> Load a
onLoad (Sink observe) (Load work) = Load (liftEffect observe *> work)

type AsyncOptions a =
  ( name :: String
  , equals :: Equality a
  -- | Where the value loads when the page is server-rendered. Default `onClient`.
  , ssr :: AsyncSsr a
  -- | Hold the streamed shell until this value is ready.
  , deferStream :: Boolean
  -- | Shown during the first load instead of suspending to a `loading`
  -- | fallback. It's also what the server renders for an `onClient` value.
  , loadingValue :: a
  , lazy :: Boolean
  , unobserved :: Sink Unit
  )

-- | Where an async value loads when the page is server-rendered.
newtype AsyncSsr a = AsyncSsr
  { source :: String
  , encode :: Nullable (a -> Json)
  , decode :: Nullable (Json -> Either String a)
  }

type role AsyncSsr nominal

-- | Load on the client; the server renders the loading fallback.
onClient :: forall a. AsyncSsr a
onClient = AsyncSsr { source: "client", encode: null, decode: null }

-- | Load on the server and send the value with the page.
serialized :: forall a. Serializable a => AsyncSsr a
serialized = withCodec Wire.codec

-- | Load on the server and send the value encoded as JSON.
withCodec :: forall a. Codec.Codec a -> AsyncSsr a
withCodec codec = AsyncSsr { source: "server", encode: notNull (Codec.encode codec), decode: notNull (Codec.decode codec) }

-- | Re-runs one async value's work even though its inputs haven't changed.
foreign import data Refresh :: Type -> Type

-- | Use `Control.await` to render the result with a fallback, derive another
-- | `Async`, or wait for it in `Aff` with `resolve`.
createAsync :: forall a. Accessor (Load a) -> Setup (Async a /\ Refresh a)
createAsync = createAsyncWith {}

-- | Takes any subset of `AsyncOptions`. With a `loadingValue` there is always
-- | a value to read, so the result is an `Accessor`.
createAsyncWith
  :: forall f a given missing
   . Row.Union given missing (AsyncOptions a)
  => AsyncResult given f
  => { | given }
  -> Accessor (Load a)
  -> Setup (f a /\ Refresh a)
createAsyncWith options compute = createAsyncFromWith options (fromAccessor compute)

-- | `createAsync` whose work depends on other async values; it waits for them.
createAsyncFrom :: forall a. Async (Load a) -> Setup (Async a /\ Refresh a)
createAsyncFrom = createAsyncFromWith {}

-- | Takes any subset of `AsyncOptions`, like `createAsyncWith`.
createAsyncFromWith
  :: forall f a given missing
   . Row.Union given missing (AsyncOptions a)
  => AsyncResult given f
  => { | given }
  -> Async (Load a)
  -> Setup (f a /\ Refresh a)
createAsyncFromWith options compute = Setup do
  parts <- runEffectFn4 createAsyncImpl affPromise either options (toAccessor compute)
  pure (fromAccessor parts.value /\ parts.refresh)

-- | `Accessor` when the options have a `loadingValue`, `Async` otherwise.
class AsyncResult :: Row Type -> (Type -> Type) -> Constraint
class Tracked f <= AsyncResult given f | given -> f

instance (RowToList given list, AsyncResultList list f) => AsyncResult given f

class AsyncResultList :: RowList Type -> (Type -> Type) -> Constraint
class Tracked f <= AsyncResultList list f | list -> f

instance AsyncResultList RL.Nil Async
else instance AsyncResultList (RL.Cons "loadingValue" a rest) Accessor
else instance AsyncResultList rest f => AsyncResultList (RL.Cons label a rest) f

foreign import createAsyncImpl
  :: forall options a
   . EffectFn4
       AffPromise
       (forall r. (String -> r) -> (a -> r) -> Either String a -> r)
       { | options }
       (Accessor (Load a))
       { value :: Accessor a, refresh :: Refresh a }

-- | Re-runs the async work in the background.
refresh :: forall m a. CanWrite m => Refresh a -> m Unit
refresh target = write (runEffectFn1 refreshImpl target)

foreign import refreshImpl :: forall a. EffectFn1 (Refresh a) Unit

-- | Re-runs the async work and waits until the graph settles with the new value.
-- | Killing the fiber stops waiting.
refreshAff :: forall a. Refresh a -> Aff a
refreshAff target = makeAff \done -> do
  cancel <- runEffectFn3 refreshAffImpl target (mkEffectFn1 (done <<< Right)) (mkEffectFn1 (done <<< Left))
  pure (effectCanceler cancel)

foreign import refreshAffImpl :: forall a. EffectFn3 (Refresh a) (EffectFn1 a Unit) (EffectFn1 Error Unit) (Effect Unit)

-- | `true` while a change to `accessor`'s value is in flight. Not `true` for
-- | the first load (that's what loading boundaries are for), nor for a bare
-- | `refresh`.
isPending :: forall f a. Tracked f => f a -> Accessor Boolean
isPending = isPendingImpl <<< toAccessor

foreign import isPendingImpl :: forall a. Accessor a -> Accessor Boolean

-- | The in-flight value where one exists, instead of the settled one.
latest :: forall f a. Tracked f => f a -> f a
latest = fromAccessor <<< latestImpl <<< toAccessor

foreign import latestImpl :: forall a. Accessor a -> Accessor a

-- | Waits for `value` to settle and returns it. Killing the fiber disposes the
-- | internal watcher cleanly.
resolve :: forall f a. Tracked f => f a -> Aff a
resolve value = makeAff \done -> do
  cancel <- runEffectFn3 resolveImpl (toAccessor value) (mkEffectFn1 (done <<< Right)) (mkEffectFn1 (done <<< Left))
  pure (effectCanceler cancel)

foreign import resolveImpl :: forall a. EffectFn3 (Accessor a) (EffectFn1 a Unit) (EffectFn1 Error Unit) (Effect Unit)

type UntilOptions =
  ( -- | Fail with a `TimeoutError` if the value doesn't arrive in time.
    timeout :: Milliseconds
  )

-- | Waits until `predicate` is `Just`, re-checking as its sources change. Reads
-- | see settled state, so an optimistic write can't satisfy it. Killing the
-- | fiber stops waiting.
until :: forall f a. Tracked f => f (Maybe a) -> Aff a
until = untilWith {}

-- | Takes any subset of `UntilOptions`.
untilWith
  :: forall f a given missing
   . Tracked f
  => Row.Union given missing UntilOptions
  => { | given }
  -> f (Maybe a)
  -> Aff a
untilWith options predicate = makeAff \done -> do
  cancel <- runEffectFn4 untilImpl options (toNullable <<< map { value: _ } <$> toAccessor predicate)
    (mkEffectFn1 (done <<< Right <<< _.value))
    (mkEffectFn1 (done <<< Left))
  pure (effectCanceler cancel)

foreign import untilImpl
  :: forall options a
   . EffectFn4 { | options } (Accessor (Nullable { value :: a })) (EffectFn1 { value :: a } Unit) (EffectFn1 Error Unit) (Effect Unit)
