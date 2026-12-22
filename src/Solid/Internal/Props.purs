-- | Element props. A type class turns each record field into a `Prop`, checking
-- | it against the element's row (`Solid.DOM.HTML`).
module Solid.Internal.Props
  ( Prop
  , class Props
  , props
  , class Fields
  , fields
  , class PropFor
  , propFor
  , class Attribute
  , attribute
  , class AttrAccepts
  , renderAttr
  , class PropBinding
  , propBinding
  , class Prefix
  , class Entries
  , entries
  , class AllBindings
  , class Children
  , toChildren
  , typedElement
  , typedVoidElement
  , applyProps
  , TrustedHtml(..)
  ) where

import Prelude

import Data.Array as Array
import Data.Function.Uncurried (Fn2, Fn3, Fn4, runFn2, runFn3, runFn4)
import Data.Maybe (Maybe, maybe)
import Data.Symbol (class IsSymbol, reflectSymbol)
import Effect (Effect)
import Foreign (Foreign, unsafeToForeign)
import Prim.Row as Row
import Prim.RowList as RL
import Prim.Symbol as Symbol
import Solid.DOM.Aria (Aria)
import Solid.DOM.AttrValue (class AttrValue, SvgValue, toAttrValue)
import Solid.Internal.Names (attributeName, eventName)
import Solid.Internal.Tracked (Accessor)
import Solid.JSX (class Binding, JSX, text)
import Type.Equality (class TypeEquals, to)
import Type.Proxy (Proxy(..))

-- | Sets one field of the props object that Solid reads.
foreign import data Prop :: Type

newtype TrustedHtml = TrustedHtml String

class Props :: Row Type -> Row Type -> Constraint
class Props row props where
  props :: Array (Record props -> Prop)

instance (RL.RowToList props list, Fields row list props) => Props row props where
  props = fields @row @list

class Fields :: Row Type -> RL.RowList Type -> Row Type -> Constraint
class Fields row list props where
  fields :: Array (Record props -> Prop)

instance Fields row RL.Nil props where
  fields = []

instance (IsSymbol label, PropFor row label value, Fields row rest props) => Fields row (RL.Cons label value rest) props where
  fields = Array.cons (runFn2 field name (propFor @row @label @value name)) (fields @row @rest)
    where
    name = reflectSymbol (Proxy @label)

class PropFor :: Row Type -> Symbol -> Type -> Constraint
class PropFor row label value where
  propFor :: String -> value -> Prop

instance (Row.Cons "$element" element rest row, TypeEquals value (element -> Effect Unit)) => PropFor row "ref" value where
  propFor name = runFn2 effectProp name <<< to
else instance Entries Boolean value => PropFor row "class" value where
  propFor = entries @Boolean
else instance Entries String value => PropFor row "style" value where
  propFor = entries @String
else instance Binding value TrustedHtml => PropFor row "innerHTML" value where
  propFor = runFn3 bindingProp unsafeToForeign
else instance Binding value TrustedHtml => PropFor row "srcDoc" value where
  propFor _ = runFn3 bindingProp unsafeToForeign "srcdoc"
else instance PropBinding String value => PropFor row "role" value where
  propFor = propBinding @String identity
else instance (Prefix label two five, Attribute two five row label value) => PropFor row label value where
  propFor = attribute @two @five @row @label

-- | The first two and five characters of a label.
class Prefix :: Symbol -> Symbol -> Symbol -> Constraint
class Prefix label two five | label -> two five

instance
  ( Symbol.Append label "     " padded
  , Symbol.Cons a t1 padded
  , Symbol.Cons b t2 t1
  , Symbol.Cons c t3 t2
  , Symbol.Cons d t4 t3
  , Symbol.Cons e t5 t4
  , Symbol.Append a b two
  , Symbol.Append two c three
  , Symbol.Append three d four
  , Symbol.Append four e five
  ) =>
  Prefix label two five

class Attribute :: Symbol -> Symbol -> Row Type -> Symbol -> Type -> Constraint
class Attribute two five row label value where
  attribute :: String -> value -> Prop

instance PropBinding String value => Attribute two "data-" row label value where
  attribute = propBinding @String identity
else instance (Row.Cons label type_ rest Aria, PropBinding type_ value) => Attribute two "aria-" row label value where
  attribute = propBinding @type_ toText
else instance (Row.Cons label event rest row, TypeEquals value (event -> Effect Unit)) => Attribute "on" five row label value where
  attribute name = runFn2 effectProp (eventName name) <<< to
else instance (Row.Cons label type_ rest row, PropBinding type_ value) => Attribute two five row label value where
  attribute = propBinding @type_ identity <<< attributeName

-- | Which concrete PureScript values an attribute row type accepts.
class AttrAccepts :: Type -> Type -> Constraint
class AttrAccepts target value where
  renderAttr :: value -> Foreign

instance AttrAccepts SvgValue String where
  renderAttr = toAttrValue
else instance AttrAccepts SvgValue Int where
  renderAttr = toAttrValue
else instance AttrAccepts SvgValue Number where
  renderAttr = toAttrValue
else instance (TypeEquals value target, AttrValue target) => AttrAccepts target value where
  renderAttr = toAttrValue <<< to

-- | An attribute value: `a`, `Maybe a`, `Accessor a`, or `Accessor (Maybe a)`.
-- | `Nothing` omits or removes the attribute.
class PropBinding :: Type -> Type -> Constraint
class PropBinding target value where
  propBinding :: (Foreign -> Foreign) -> String -> value -> Prop

instance AttrAccepts target a => PropBinding target (Accessor (Maybe a)) where
  propBinding post = runFn3 bindingProp (maybe undefinedAttr (post <<< (renderAttr @target :: a -> Foreign)))
else instance AttrAccepts target a => PropBinding target (Maybe a) where
  propBinding post = runFn3 bindingProp (maybe undefinedAttr (post <<< (renderAttr @target :: a -> Foreign)))
else instance AttrAccepts target a => PropBinding target (Accessor a) where
  propBinding post = runFn3 bindingProp (post <<< (renderAttr @target :: a -> Foreign))
else instance AttrAccepts target a => PropBinding target a where
  propBinding post = runFn3 bindingProp (post <<< (renderAttr @target :: a -> Foreign))

-- | ARIA booleans are the strings "true" and "false"; `undefined` stays `undefined`.
foreign import toText :: Foreign -> Foreign
foreign import undefinedAttr :: Foreign

-- | `class` and `style`: text, or a record of class toggles or CSS properties.
class Entries :: Type -> Type -> Constraint
class Entries type_ value where
  entries :: String -> value -> Prop

instance (RL.RowToList record list, AllBindings type_ list) => Entries type_ (Record record) where
  entries = runFn2 recordProp
else instance Binding value String => Entries type_ value where
  entries = runFn3 bindingProp unsafeToForeign

class AllBindings :: Type -> RL.RowList Type -> Constraint
class AllBindings type_ list

instance AllBindings type_ RL.Nil
instance (Binding value type_, AllBindings type_ rest) => AllBindings type_ (RL.Cons label value rest)

foreign import field :: forall value props. Fn2 String (value -> Prop) (Record props -> Prop)
foreign import bindingProp :: forall a value. Fn3 (a -> Foreign) String value Prop
foreign import recordProp :: forall record. Fn2 String (Record record) Prop
foreign import effectProp :: forall a. Fn2 String (a -> Effect Unit) Prop

-- | One element, an array of elements, or text (a `String` or an accessor).
class Children :: Type -> Constraint
class Children children where
  toChildren :: children -> Array JSX

instance Children JSX where
  toChildren child = [ child ]
else instance TypeEquals child JSX => Children (Array child) where
  toChildren = map to
else instance Binding text String => Children text where
  toChildren value = [ text value ]

applyProps :: forall @row props. Props row props => Record props -> Array Prop
applyProps record = props @row <#> (_ $ record)

typedElement :: forall @row props children. Props row props => Children children => Boolean -> String -> Record props -> children -> JSX
typedElement svg tag = runFn4 elementImpl svg tag (props @row) toChildren

typedVoidElement :: forall @row props. Props row props => String -> Record props -> JSX
typedVoidElement tag = runFn2 voidElementImpl tag (props @row)

foreign import elementImpl
  :: forall props children. Fn4 Boolean String (Array (Record props -> Prop)) (children -> Array JSX) (Record props -> children -> JSX)

foreign import voidElementImpl :: forall props. Fn2 String (Array (Record props -> Prop)) (Record props -> JSX)
