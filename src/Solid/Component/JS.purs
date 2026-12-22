-- | Solid components written in JavaScript, declared with their props:
-- |
-- | ```purescript
-- | foreign import datePicker
-- |   :: JsComponent (value :: Accessor String, onChange :: EffectFn1 String Unit, children :: JSX)
-- |
-- | picker = jsElement datePicker { value: date, onChange: mkEffectFn1 (set setDate) }
-- | ```
-- |
-- | An `Accessor` or `JSX` prop is a plain value to the component, read when it
-- | needs it. Every other prop is passed as it is, and any can be left out.
module Solid.Component.JS
  ( JsComponent
  , jsElement
  , JsField
  , class JsProps
  , jsProps
  , class JsProp
  , jsProp
  ) where

import Data.Array as Array
import Data.Function.Uncurried (Fn2, Fn3, runFn2, runFn3)
import Data.Symbol (class IsSymbol, reflectSymbol)
import Prim.Row as Row
import Prim.RowList as RL
import Record.Unsafe (unsafeGet)
import Solid.JSX (JSX)
import Solid.Signal (Accessor)
import Type.Proxy (Proxy(..))

foreign import data JsComponent :: Row Type -> Type

jsElement
  :: forall props given missing list
   . Row.Union given missing props
  => RL.RowToList given list
  => JsProps list given
  => JsComponent props
  -> Record given
  -> JSX
jsElement component record = runFn2 jsElementImpl component (jsProps @list record)

foreign import jsElementImpl :: forall props. Fn2 (JsComponent props) (Array JsField) JSX

foreign import data JsField :: Type

foreign import jsField :: forall a. Fn3 Boolean String a JsField

class JsProps :: RL.RowList Type -> Row Type -> Constraint
class JsProps list given where
  jsProps :: Record given -> Array JsField

instance JsProps RL.Nil given where
  jsProps _ = []

instance (IsSymbol label, JsProp a, JsProps rest given) => JsProps (RL.Cons label a rest) given where
  jsProps record = Array.cons (jsProp label (unsafeGet label record :: a)) (jsProps @rest record)
    where
    label = reflectSymbol (Proxy @label)

class JsProp :: Type -> Constraint
class JsProp a where
  jsProp :: String -> a -> JsField

instance JsProp (Accessor a) where
  jsProp = runFn3 jsField true
else instance JsProp JSX where
  jsProp = runFn3 jsField true
else instance JsProp a where
  jsProp = runFn3 jsField false
