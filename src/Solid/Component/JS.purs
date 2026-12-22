-- | Solid components written in JavaScript, declared with their props:
-- |
-- | ```purescript
-- | foreign import datePicker
-- |   :: JsComponent (value :: Accessor String, onChange :: String -> Effect Unit, children :: JSX)
-- |
-- | picker = jsElement datePicker { value: date, onChange: set setDate }
-- | ```
-- |
-- | An `Accessor` prop accepts either an `Accessor a` (passed as a reactive
-- | getter) or a plain `a`. `JSX` and `Array JSX` props become lazy getters,
-- | `Effect Unit` and `a -> Effect Unit` callbacks are invoked automatically,
-- | and any prop can be left out.
-- |
-- | Use `toJsComponent` to export a PureScript component to JavaScript/TSX with
-- | automatic prop conversion back to PureScript types.
module Solid.Component.JS
  ( JsComponent
  , ExportedJsComponent
  , jsElement
  , toJsComponent
  , JsField
  , class JsProps
  , jsProps
  , class JsProp
  , jsProp
  , JsPropReader
  , class FromJsProps
  , fromJsProps
  , class FromJsProp
  , fromJsProp
  ) where

import Prelude

import Data.Array as Array
import Data.Function.Uncurried (Fn2, Fn3, runFn2, runFn3)
import Data.Maybe (Maybe)
import Data.Nullable (Nullable, toMaybe)
import Data.Symbol (class IsSymbol, reflectSymbol)
import Effect (Effect)
import Foreign (Foreign)
import Prim.Row as Row
import Prim.RowList as RL
import Record.Unsafe (unsafeGet)
import Solid.JSX (JSX)
import Solid.Signal (Accessor)
import Type.Equality (class TypeEquals, to)
import Type.Proxy (Proxy(..))
import Unsafe.Coerce (unsafeCoerce)

foreign import data JsComponent :: Row Type -> Type

-- | A PureScript component wrapped for JavaScript/TSX Solid callers.
foreign import data ExportedJsComponent :: Row Type -> Type

jsElement
  :: forall props given list
   . RL.RowToList given list
  => JsProps props list given
  => JsComponent props
  -> Record given
  -> JSX
jsElement component record = runFn2 jsElementImpl component (jsProps @props @list record)

-- | Wraps a PureScript component so JavaScript/TSX Solid code can render it.
-- | Converts incoming JS property getters to `Accessor` / `JSX` / `Array JSX`,
-- | plain functions to `Effect` callbacks, and nullable/missing fields to `Maybe`.
toJsComponent
  :: forall props list
   . RL.RowToList props list
  => FromJsProps list
  => (Record props -> JSX)
  -> ExportedJsComponent props
toJsComponent render = runFn2 toJsComponentImpl (fromJsProps @list) render

foreign import jsElementImpl :: forall props. Fn2 (JsComponent props) (Array JsField) JSX
foreign import toJsComponentImpl :: forall props. Fn2 (Array JsPropReader) (Record props -> JSX) (ExportedJsComponent props)

foreign import data JsField :: Type
foreign import data JsPropReader :: Type

foreign import jsField :: forall a. Fn3 Int String a JsField
foreign import jsReader :: Fn3 Int String (Nullable Foreign -> Maybe Foreign) JsPropReader

class JsProps :: Row Type -> RL.RowList Type -> Row Type -> Constraint
class JsProps expected list given where
  jsProps :: Record given -> Array JsField

instance JsProps expected RL.Nil given where
  jsProps _ = []

instance
  ( IsSymbol label
  , Row.Cons label expectedType rest expected
  , JsProp expectedType actualType
  , JsProps expected restGiven given
  ) =>
  JsProps expected (RL.Cons label actualType restGiven) given where
  jsProps record = Array.cons (jsProp @expectedType label (unsafeGet label record :: actualType)) (jsProps @expected @restGiven record)
    where
    label = reflectSymbol (Proxy @label)

class JsProp :: Type -> Type -> Constraint
class JsProp expected actual where
  jsProp :: String -> actual -> JsField

instance TypeEquals b a => JsProp (Accessor a) (Accessor b) where
  jsProp name value = runFn3 jsField 1 name (unsafeCoerce value :: Accessor a)
else instance TypeEquals actual a => JsProp (Accessor a) actual where
  jsProp name = runFn3 jsField 0 name <<< to
else instance TypeEquals actual JSX => JsProp JSX actual where
  jsProp name = runFn3 jsField 1 name <<< to
else instance TypeEquals actual (Array JSX) => JsProp (Array JSX) actual where
  jsProp name = runFn3 jsField 2 name <<< to
else instance TypeEquals actual (Effect Unit) => JsProp (Effect Unit) actual where
  jsProp name = runFn3 jsField 3 name <<< to
else instance TypeEquals actual (a -> Effect Unit) => JsProp (a -> Effect Unit) actual where
  jsProp name = runFn3 jsField 4 name <<< to
else instance TypeEquals actual expected => JsProp expected actual where
  jsProp name = runFn3 jsField 0 name <<< to

class FromJsProps :: RL.RowList Type -> Constraint
class FromJsProps list where
  fromJsProps :: Array JsPropReader

instance FromJsProps RL.Nil where
  fromJsProps = []

instance (IsSymbol label, FromJsProp fieldType, FromJsProps rest) => FromJsProps (RL.Cons label fieldType rest) where
  fromJsProps = Array.cons (fromJsProp @fieldType (reflectSymbol (Proxy @label))) (fromJsProps @rest)

class FromJsProp :: Type -> Constraint
class FromJsProp fieldType where
  fromJsProp :: String -> JsPropReader

instance FromJsProp (Accessor (Maybe a)) where
  fromJsProp name = runFn3 jsReader 6 name toMaybe
else instance FromJsProp (Accessor a) where
  fromJsProp name = runFn3 jsReader 1 name toMaybe
else instance FromJsProp JSX where
  fromJsProp name = runFn3 jsReader 1 name toMaybe
else instance FromJsProp (Array JSX) where
  fromJsProp name = runFn3 jsReader 2 name toMaybe
else instance FromJsProp (Effect Unit) where
  fromJsProp name = runFn3 jsReader 3 name toMaybe
else instance FromJsProp (a -> Effect Unit) where
  fromJsProp name = runFn3 jsReader 4 name toMaybe
else instance FromJsProp (Maybe (Effect Unit)) where
  fromJsProp name = runFn3 jsReader 7 name toMaybe
else instance FromJsProp (Maybe (a -> Effect Unit)) where
  fromJsProp name = runFn3 jsReader 8 name toMaybe
else instance FromJsProp (Maybe a) where
  fromJsProp name = runFn3 jsReader 5 name toMaybe
else instance FromJsProp a where
  fromJsProp name = runFn3 jsReader 0 name toMaybe
