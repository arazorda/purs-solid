-- | Control flow. A branch is only created while it's shown; render callbacks
-- | run in `Setup`, so each item or branch owns its state until it leaves.
-- |
-- | Use await to supply a loading fallback for async inputs.
module Solid.Control
  ( when
  , whenElse
  , showMaybe
  , showMaybeElse
  , showMaybeKeyed
  , showMaybeKeyedElse
  , forEach
  , forEachElse
  , forEachWithIndex
  , forEachWithIndexElse
  , forEachByReference
  , forEachByReferenceElse
  , forEachByReferenceWithIndex
  , forEachByReferenceWithIndexElse
  , forEachUnkeyed
  , forEachUnkeyedElse
  , forEachBy
  , forEachByElse
  , forEachByWithIndex
  , forEachByWithIndexElse
  , repeat
  , repeatElse
  , Case
  , match
  , matchMaybe
  , switch
  , switch_
  , caseOn
  , constructorName
  , class ConstructorName
  , constructorNameOf
  , loading
  , loadingOn
  , class Dependency
  , class Dependencies
  , class DependencyRep
  , await
  , awaitOn
  , awaitStore
  , errored
  , RevealOrder
  , sequential
  , together
  , natural
  , RevealOptions
  , reveal
  , portal
  , portalAt
  , dynamic
  , module Exports
  , noHydration
  , hydration
  ) where

import Prelude hiding (when)

import Data.Either (Either)
import Data.Function.Uncurried (runFn2, runFn3, runFn4)
import Data.Generic.Rep (class Generic, Argument, Constructor, NoArguments, Product, Sum(..), from)
import Data.Maybe (Maybe(..), maybe)
import Data.Nullable (Nullable, notNull, null, toNullable)
import Data.Symbol (class IsSymbol, reflectSymbol)
import Data.Tuple (Tuple)
import Effect (Effect)
import Effect.Exception (Error)
import Prim.Row as Row
import Prim.RowList as RL
import Prim.TypeError (class Fail, Text)
import Solid.Component (Component)
import Solid.Component as Component
import Solid.Internal.Equality (eqEquality)
import Solid.Internal.Identity (class StableIdentity, KeyedArray, Reference(..), entries)
import Solid.Internal.Identity (class StableIdentity) as Exports
import Solid.Internal.Store (Store, AsyncStore)
import Solid.Internal.Tracked (Accessor, Async, toAccessor, initialImpl)
import Solid.Internal.View (JSX, WhenValue, empty, erroredImpl, forImpl, forWithIndexImpl, hydrationImpl, keyedBy, keyedByIdentity, keyedByPosition, loadingImpl, matchImpl, matchMaybeImpl, noHydrationImpl, portalImpl, repeatImpl, revealImpl, showImpl, showMaybeImpl, switchImpl, whenValue)
import Solid.Internal.View as View
import Solid.Reactivity (createMemoWith)
import Solid.Store as Store
import Solid.Internal.Setup (Setup(..), runSetup)
import Type.Proxy (Proxy(..))
import Unsafe.Coerce (unsafeCoerce)
import Web.DOM.Element (Element)

when :: Accessor Boolean -> JSX -> JSX
when condition content = runFn3 showImpl condition empty content

whenElse :: Accessor Boolean -> JSX -> JSX -> JSX
whenElse condition content fallback = runFn3 showImpl condition fallback content

toWhen :: forall a. Accessor (Maybe a) -> Accessor (Nullable (WhenValue a))
toWhen = map (maybe null (notNull <<< whenValue))

-- | The branch is created once and reads the current value through the accessor.
showMaybe :: forall a. Accessor (Maybe a) -> (Accessor a -> Setup JSX) -> JSX
showMaybe value render = showMaybeElse value render empty

showMaybeElse :: forall a. Accessor (Maybe a) -> (Accessor a -> Setup JSX) -> JSX -> JSX
showMaybeElse value render fallback = runFn4 showMaybeImpl false (toWhen value) fallback (runSetup <<< render)

-- | Re-creates the branch whenever the value changes (by identity).
showMaybeKeyed :: forall a. Accessor (Maybe a) -> (a -> Setup JSX) -> JSX
showMaybeKeyed value render = showMaybeKeyedElse value render empty

showMaybeKeyedElse :: forall a. Accessor (Maybe a) -> (a -> Setup JSX) -> JSX -> JSX
showMaybeKeyedElse value render fallback = runFn4 showMaybeImpl true (toWhen value) fallback (runSetup <<< render)

-- | Keyed by the items themselves: an item's view is created once and moved
-- | with the item. For primitives and store cursors (`Store.items`).
-- | The `WithIndex` variants also pass each row's current index, which costs
-- | a signal per row and Solid's fast path for small moves.
forEach :: forall a. StableIdentity a => Accessor (Array a) -> (a -> Setup JSX) -> JSX
forEach items render = forEachElse items render empty

forEachElse :: forall a. StableIdentity a => Accessor (Array a) -> (a -> Setup JSX) -> JSX -> JSX
forEachElse items render fallback = runFn4 forImpl keyedByIdentity items fallback (runSetup <<< render)

forEachWithIndex :: forall a. StableIdentity a => Accessor (Array a) -> (a -> Accessor Int -> Setup JSX) -> JSX
forEachWithIndex items render = forEachWithIndexElse items render empty

forEachWithIndexElse :: forall a. StableIdentity a => Accessor (Array a) -> (a -> Accessor Int -> Setup JSX) -> JSX -> JSX
forEachWithIndexElse items render fallback = runFn4 forWithIndexImpl keyedByIdentity items fallback (\item index -> runSetup (render item index))

-- | `forEach` for any values, keyed by reference (`===`). Rows survive only
-- | while the list keeps the same values (moving or filtering them, not
-- | rebuilding them).
forEachByReference :: forall a. Accessor (Array (Reference a)) -> (a -> Setup JSX) -> JSX
forEachByReference items render = forEachByReferenceElse items render empty

forEachByReferenceElse :: forall a. Accessor (Array (Reference a)) -> (a -> Setup JSX) -> JSX -> JSX
forEachByReferenceElse items render fallback = runFn4 forImpl keyedByIdentity items fallback (\(Reference item) -> runSetup (render item))

forEachByReferenceWithIndex :: forall a. Accessor (Array (Reference a)) -> (a -> Accessor Int -> Setup JSX) -> JSX
forEachByReferenceWithIndex items render = forEachByReferenceWithIndexElse items render empty

forEachByReferenceWithIndexElse :: forall a. Accessor (Array (Reference a)) -> (a -> Accessor Int -> Setup JSX) -> JSX -> JSX
forEachByReferenceWithIndexElse items render fallback = runFn4 forWithIndexImpl keyedByIdentity items fallback (\(Reference item) index -> runSetup (render item index))

-- | Keyed by position: the view at each index stays and its item accessor updates.
forEachUnkeyed :: forall a. Accessor (Array a) -> (Accessor a -> Int -> Setup JSX) -> JSX
forEachUnkeyed items render = forEachUnkeyedElse items render empty

forEachUnkeyedElse :: forall a. Accessor (Array a) -> (Accessor a -> Int -> Setup JSX) -> JSX -> JSX
forEachUnkeyedElse items render fallback = runFn4 forWithIndexImpl keyedByPosition items fallback (\item index -> runSetup (render item index))

-- | Keyed by the validated keys from Solid.KeyedArray; the item accessor updates to the newest value.
forEachBy :: forall field a k. Accessor (KeyedArray field k a) -> (Accessor a -> Setup JSX) -> JSX
forEachBy items render = forEachByElse items render empty

forEachByElse :: forall field a k. Accessor (KeyedArray field k a) -> (Accessor a -> Setup JSX) -> JSX -> JSX
forEachByElse items render fallback = runFn4 forImpl (keyedBy _.key) (entries <$> items) fallback (runSetup <<< render <<< map _.value)

forEachByWithIndex :: forall field a k. Accessor (KeyedArray field k a) -> (Accessor a -> Accessor Int -> Setup JSX) -> JSX
forEachByWithIndex items render = forEachByWithIndexElse items render empty

forEachByWithIndexElse :: forall field a k. Accessor (KeyedArray field k a) -> (Accessor a -> Accessor Int -> Setup JSX) -> JSX -> JSX
forEachByWithIndexElse items render fallback = runFn4 forWithIndexImpl (keyedBy _.key) (entries <$> items) fallback (\item index -> runSetup (render (_.value <$> item) index))

-- | Renders the indices `0 .. count - 1`.
repeat :: Accessor Int -> (Int -> Setup JSX) -> JSX
repeat count render = repeatElse count render empty

repeatElse :: Accessor Int -> (Int -> Setup JSX) -> JSX -> JSX
repeatElse count render fallback = runFn3 repeatImpl count fallback (runSetup <<< render)

newtype Case = Case JSX

match :: Accessor Boolean -> JSX -> Case
match condition content = Case (runFn2 matchImpl condition content)

matchMaybe :: forall a. Accessor (Maybe a) -> (a -> Setup JSX) -> Case
matchMaybe value render = Case (runFn2 matchMaybeImpl (toWhen value) (runSetup <<< render))

-- | The first case whose condition holds, else `fallback`.
switch :: Array Case -> JSX -> JSX
switch cases fallback = runFn2 switchImpl (caseJsx <$> cases) fallback
  where
  caseJsx (Case jsx) = jsx

switch_ :: Array Case -> JSX
switch_ cases = switch cases empty

-- | Renders a branch per key of `value`, rebuilding it only when the key
-- | changes (by `Eq`). The branch gets the value it was built for, to pattern
-- | match on, and the accessor for later changes under the same key:
-- |
-- | ```purescript
-- | caseOn constructorName page \current latest -> case current of
-- |   Home -> homeView
-- |   Profile _ -> profileView latest
-- | ```
caseOn :: forall a k. Eq k => (a -> k) -> Accessor a -> (a -> Accessor a -> Setup JSX) -> JSX
caseOn toKey value render = Component.element branches {}
  where
  branches = Component.component \_ -> do
    key <- createMemoWith { equals: eqEquality } (toKey <$> value)
    pure $ showMaybeKeyed (Just <$> key) \_ -> Setup (initialImpl value) >>= \initial -> render initial value

-- | The name of a value's constructor, e.g. to key `caseOn` by constructor.
constructorName :: forall a rep. Generic a rep => ConstructorName rep => a -> String
constructorName = constructorNameOf <<< from

class ConstructorName rep where
  constructorNameOf :: rep -> String

instance (ConstructorName a, ConstructorName b) => ConstructorName (Sum a b) where
  constructorNameOf (Inl a) = constructorNameOf a
  constructorNameOf (Inr b) = constructorNameOf b

instance IsSymbol name => ConstructorName (Constructor name arguments) where
  constructorNameOf _ = reflectSymbol (Proxy :: Proxy name)

-- | Shows `fallback` only on the first load; later updates keep the current
-- | content visible (use `Solid.Async.isPending` to show them).
loading :: JSX -> JSX -> JSX
loading fallback content = runFn3 loadingImpl null fallback content

-- | Only evaluated dependencies, including aggregates of several reads.
class Dependency :: Type -> Constraint
class Dependency a

instance Fail (Text "Read the nested Accessor before passing it to loadingOn") => Dependency (Accessor a)
else instance Fail (Text "Await the nested Async before passing it to loadingOn") => Dependency (Async a)
else instance Fail (Text "Pass a computed dependency, not a function") => Dependency (a -> b)
else instance Dependency a => Dependency (Array a)
else instance Dependency a => Dependency (Maybe a)
else instance Dependency a => Dependency (Nullable a)
else instance (Dependency a, Dependency b) => Dependency (Tuple a b)
else instance (Dependency a, Dependency b) => Dependency (Either a b)
else instance (RL.RowToList row fields, Dependencies fields) => Dependency (Record row)
else instance Dependency String
else instance Dependency Boolean
else instance Dependency Char
else instance Dependency Int
else instance Dependency Number
else instance Dependency Unit
else instance (Generic a rep, DependencyRep rep) => Dependency a

-- Derive Generic on domain types. Inspect every constructor, including
-- alternatives absent from the current value, without traversing at runtime.
class DependencyRep :: Type -> Constraint
class DependencyRep rep

instance DependencyRep NoArguments
instance Dependency a => DependencyRep (Argument a)
instance DependencyRep fields => DependencyRep (Constructor name fields)
instance (DependencyRep a, DependencyRep b) => DependencyRep (Sum a b)
instance (DependencyRep a, DependencyRep b) => DependencyRep (Product a b)

class Dependencies :: RL.RowList Type -> Constraint
class Dependencies fields

instance Dependencies RL.Nil
instance (Dependency a, Dependencies rest) => Dependencies (RL.Cons label a rest)

-- | The reads in the dependency expression trigger this boundary. Solid
-- | ignores its return value.
loadingOn :: forall a. Dependency a => Accessor a -> JSX -> JSX -> JSX
loadingOn key fallback content = runFn3 loadingImpl (notNull key) fallback content

-- | Expose the source to a view under a loading boundary. The view stays
-- | reactive across refreshes and can contain several reads of the source.
await :: forall a. JSX -> Async a -> (Accessor a -> JSX) -> JSX
await fallback source render = loading fallback (readyView source render)

awaitOn :: forall key a. Dependency key => Accessor key -> JSX -> Async a -> (Accessor a -> JSX) -> JSX
awaitOn key fallback source render = loadingOn key fallback (readyView source render)

-- Force the first read even when the view only reads in a later handler.
-- Non-keyed Show retains the branch across subsequent values.
readyView :: forall a. Async a -> (Accessor a -> JSX) -> JSX
readyView source render = showMaybe (Just <$> toAccessor source) (pure <<< render)

-- | Store cursors use the same representation before and after loading.
awaitStore :: forall s. JSX -> AsyncStore s -> (Store s -> JSX) -> JSX
awaitStore fallback source render = loading fallback (readyView (Store.value source) (const (render (unsafeCoerce source))))

-- | The fallback receives the error and a `reset` effect (call it from an
-- | event handler) that retries.
errored :: (Accessor Error -> Effect Unit -> Setup JSX) -> JSX -> JSX
errored renderFallback content =
  runFn2 erroredImpl (\error reset -> runSetup (renderFallback error reset)) content

newtype RevealOrder = RevealOrder String

derive newtype instance Eq RevealOrder

-- | In order: each waits for the ones before it.
sequential :: RevealOrder
sequential = RevealOrder "sequential"

-- | All at once, when all are ready.
together :: RevealOrder
together = RevealOrder "together"

-- | Each as soon as it's ready.
natural :: RevealOrder
natural = RevealOrder "natural"

type RevealOptions =
  ( order :: RevealOrder
  -- | Unrevealed boundaries show nothing instead of their fallbacks.
  , collapsed :: Boolean
  )

-- | Coordinates the loading boundaries among `children`. Takes any subset of
-- | `RevealOptions`.
reveal :: forall given missing. Row.Union given missing RevealOptions => { | given } -> Array JSX -> JSX
reveal = runFn2 revealImpl

-- | Renders `content` into `document.body` (client only).
portal :: JSX -> JSX
portal = runFn2 portalImpl null

-- | Renders `content` into `mount` (client only).
portalAt :: Element -> JSX -> JSX
portalAt mount = runFn2 portalImpl (toNullable (Just mount))

dynamic :: forall props. Accessor (Component { | props }) -> { | props } -> JSX
dynamic source props = runFn2 View.dynamicImpl source props

-- | Server-rendered content that isn't hydrated.
noHydration :: JSX -> JSX
noHydration = noHydrationImpl

-- | Re-enables hydration inside `noHydration`.
hydration :: JSX -> JSX
hydration = hydrationImpl
