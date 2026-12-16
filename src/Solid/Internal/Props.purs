-- | Element props as records. Each field is converted to a `Prop` by a
-- | function the instances build once per record type, so rendering only
-- | reads the fields and applies those functions. `vite/compile.mjs` reads
-- | compiled props dictionaries by these instances' names.
module Solid.Internal.Props
  ( class Props
  , props
  , class UntypedProps
  , untypedProps
  , class Children
  , contentProps
  , toChildren
  , applyProps
  , Typed
  , Untyped
  , class PropsRL
  , class Compatible
  , class CompatibleFields
  , propsRL
  , class Entry
  , entry
  , class Prefixed
  , prefixed
  , class Supports
  , class ElementType
  , class Attribute
  , attribute
  , class RowField
  , field
  , class UntypedField
  , untypedField
  , class ClassValue
  , classValue
  , class StyleValue
  , styleValue
  , class Toggles
  , toggles
  , class StyleEntries
  , styleEntries
  , class StartsWith
  , class StartsWithChar
  , typedElement
  , typedVoidElement
  , untypedElement
  , Html
  , html
  , targetValue
  , targetChecked
  ) where

import Prelude

import Data.Array as Array
import Data.Maybe (Maybe, maybe)
import Data.Nullable (Nullable, toMaybe)
import Data.Symbol (class IsSymbol, reflectSymbol)
import Effect (Effect)
import Foreign.Object as Object
import Prim.Boolean (False, True)
import Prim.Row as Row
import Prim.RowList as RL
import Prim.Symbol as Symbol
import Record.Unsafe (unsafeGet)
import Solid.DOM.Aria (Aria, class AriaValue, ariaValue)
import Solid.DOM.AttrValue (class AttrValue, toAttrValue)
import Solid.Internal.Html (TrustedHtml(..))
import Solid.Internal.Names (attributeName, eventName)
import Solid.Internal.Scope (DispatchFor(..), Sink, class CanWrite, write)
import Solid.Internal.View (class ToBinding, JSX, Namespace, Prop, bindingProp, elementWith, eventProp, propsProp, refProp, textBinding)
import Solid.Refined (SafeUrl, href)
import Solid.Signal (Binding, bindingValue, bindingSetter, set)
import Type.Equality (class TypeEquals, to)
import Type.Proxy (Proxy(..))
import Unsafe.Coerce (unsafeCoerce)
import Web.Clipboard.ClipboardEvent (ClipboardEvent)
import Web.DOM.Element (Element)
import Web.Event.Event (Event)
import Web.HTML.Event.DragEvent (DragEvent)
import Web.PointerEvent (PointerEvent)
import Web.TouchEvent (TouchEvent)
import Web.UIEvent.FocusEvent (FocusEvent)
import Web.UIEvent.KeyboardEvent (KeyboardEvent)
import Web.UIEvent.MouseEvent (MouseEvent)
import Web.UIEvent.WheelEvent (WheelEvent)

-- | The event may have bubbled, or dispatch may already have finished.
targetValue :: forall m. CanWrite m => Event -> m (Maybe String)
targetValue event = toMaybe <$> write (targetValueImpl event)

targetChecked :: forall m. CanWrite m => Event -> m (Maybe Boolean)
targetChecked event = toMaybe <$> write (targetCheckedImpl event)

foreign import targetValueImpl :: Event -> Effect (Nullable String)
foreign import targetCheckedImpl :: Event -> Effect (Nullable Boolean)

valueInput :: forall s. (String -> DispatchFor s) -> Prop ()
valueInput callback = eventProp "onInput" \event -> targetValue event >>= maybe (pure unit) (dispatch <<< callback)

checkedChange :: forall s. (Boolean -> DispatchFor s) -> Prop ()
checkedChange callback = eventProp "onChange" \event -> targetChecked event >>= maybe (pure unit) (dispatch <<< callback)

-- | Fields checked against an element's row.
data Typed (row :: Row Type)

-- | Fields taken as they are, for any tag.
data Untyped

-- | `props` is a record whose fields `row` accepts (see `Solid.DOM.HTML`).
class Props :: Row Type -> Row Type -> Constraint
class Props row props where
  props :: Array (Record props -> Prop ())

instance propsRecord ::
  ( RL.RowToList props list
  , Row.Lacks "innerHTML" props
  , Row.Lacks "textContent" props
  , Row.Lacks "srcDoc" props
  , Row.Lacks "children" props
  , CompatibleFields list props
  , PropsRL (Typed row) list props
  ) =>
  Props row props where
  props = propsRL @(Typed row) @list

class UntypedProps :: Row Type -> Constraint
class UntypedProps props where
  untypedProps :: Array (Record props -> Prop ())

instance untypedPropsRecord ::
  ( RL.RowToList props list
  , Row.Lacks "prop:innerHTML" props
  , Row.Lacks "prop:textContent" props
  , Row.Lacks "outerHTML" props
  , Row.Lacks "prop:outerHTML" props
  , Row.Lacks "innerHTML" props
  , Row.Lacks "textContent" props
  , Row.Lacks "children" props
  , CompatibleFields list props
  , PropsRL Untyped list props
  ) =>
  UntypedProps props where
  untypedProps = propsRL @Untyped @list

applyProps :: forall props r. Array (Record props -> Prop ()) -> Record props -> Array (Prop r)
applyProps converters record = unsafeCoerce (map (_ $ record) converters)

typedElement :: forall @row props children. Props row props => Children children => Namespace -> String -> Record props -> children -> JSX
typedElement namespace tag record children = elementWith namespace tag (contentProps children (applyProps (props @row) record)) (toChildren children)

typedVoidElement :: forall @row props. Props row props => Namespace -> String -> Record props -> JSX
typedVoidElement namespace tag record = elementWith namespace tag (applyProps (props @row) record) []

untypedElement :: forall props children. UntypedProps props => Children children => Namespace -> String -> Record props -> children -> JSX
untypedElement namespace tag record children = elementWith namespace tag (contentProps children (applyProps untypedProps record)) (toChildren children)

-- | An element's children: one element, text (`String` or reactive), or an array.
class Children :: Type -> Constraint
class Children children where
  toChildren :: children -> Array JSX
  contentProps :: children -> Array (Prop ()) -> Array (Prop ())

-- | A complete content alternative. It cannot appear in an array of JSX.
newtype Html = Html (Prop ())

html :: forall v. ToBinding v TrustedHtml => v -> Html
html = Html <<< bindingProp "innerHTML" (\(TrustedHtml value) -> value)

instance childrenJSX :: Children JSX where
  contentProps _ = identity
  toChildren child = [ child ]
else instance childrenArray :: TypeEquals child JSX => Children (Array child) where
  contentProps _ = identity
  toChildren = unsafeCoerce
else instance childrenHtml :: Children Html where
  contentProps (Html prop) = Array.cons prop
  toChildren _ = []
else instance childrenText :: ToBinding text String => Children text where
  contentProps _ = identity
  toChildren text = [ textBinding text ]

class CompatibleFields :: RL.RowList Type -> Row Type -> Constraint
class CompatibleFields list props

instance CompatibleFields RL.Nil props
instance (Compatible label props, CompatibleFields rest props) => CompatibleFields (RL.Cons label value rest) props

class Compatible :: Symbol -> Row Type -> Constraint
class Compatible label props

instance (Row.Lacks "value" props, Row.Lacks "onInput" props, Row.Lacks "onValueInput" props) => Compatible "bindValue" props
else instance (Row.Lacks "checked" props, Row.Lacks "onChange" props, Row.Lacks "onCheckedChange" props) => Compatible "bindChecked" props
else instance Row.Lacks "onInput" props => Compatible "onValueInput" props
else instance Row.Lacks "onChange" props => Compatible "onCheckedChange" props
else instance Compatible label props

class PropsRL :: Type -> RL.RowList Type -> Row Type -> Constraint
class PropsRL kind list props where
  propsRL :: Array (Record props -> Prop ())

instance PropsRL kind RL.Nil props where
  propsRL = []

instance (IsSymbol label, Entry kind label value, PropsRL kind rest props) => PropsRL kind (RL.Cons label value rest) props where
  propsRL =
    let
      name = reflectSymbol (Proxy @label)
      convert = entry @kind @label @value
    in
      Array.cons (\record -> convert (unsafeGet name record)) (propsRL @kind @rest @props)

-- | One field, by its label.
class Entry :: Type -> Symbol -> Type -> Constraint
class Entry kind label value where
  entry :: value -> Prop ()

instance entryRef :: (ElementType kind element, TypeEquals value (element -> Sink Unit)) => Entry kind "ref" value where
  entry callback = refProp (unsafeCoerce (to callback))
else instance entryClass :: (Supports kind "class", ClassValue value) => Entry kind "class" value where
  entry = classValue
else instance entryStyle :: (Supports kind "style", StyleValue value) => Entry kind "style" value where
  entry = styleValue
else instance entryBindValue :: (Supports kind "value", Supports kind "onInput", TypeEquals value (Binding String)) => Entry kind "bindValue" value where
  entry signal = propsProp
    [ bindingProp "value" identity (bindingValue (to signal :: Binding String))
    , valueInput (Dispatch <<< set (bindingSetter (to signal)))
    ]
else instance entryBindChecked :: (Supports kind "checked", Supports kind "onChange", TypeEquals value (Binding Boolean)) => Entry kind "bindChecked" value where
  entry signal = propsProp
    [ bindingProp "checked" identity (bindingValue (to signal :: Binding Boolean))
    , checkedChange (Dispatch <<< set (bindingSetter (to signal)))
    ]
else instance entryValueInput :: (Supports kind "value", Supports kind "onInput", TypeEquals value (String -> DispatchFor s)) => Entry kind "onValueInput" value where
  entry = valueInput <<< to
else instance entryCheckedChange :: (Supports kind "checked", Supports kind "onChange", TypeEquals value (Boolean -> DispatchFor s)) => Entry kind "onCheckedChange" value where
  entry = checkedChange <<< to
else instance entryRole :: ToBinding value String => Entry kind "role" value where
  entry = bindingProp "role" identity
else instance entryPrefixed ::
  ( StartsWith "data-" label isData
  , StartsWith "aria-" label isAria
  , StartsWith "on:" label isEvent
  , Prefixed isData isAria isEvent kind label value
  ) =>
  Entry kind label value where
  entry = prefixed @isData @isAria @isEvent @kind @label

-- | `data-*` attributes, `aria-*` attributes (from `Solid.DOM.Aria`), `on:*` events,
-- | then everything else.
class Prefixed :: Boolean -> Boolean -> Boolean -> Type -> Symbol -> Type -> Constraint
class Prefixed isData isAria isEvent kind label value where
  prefixed :: value -> Prop ()

instance prefixedData :: (IsSymbol label, ToBinding value String) => Prefixed True isAria isEvent kind label value where
  prefixed = bindingProp (reflectSymbol (Proxy @label)) identity

instance prefixedAria :: (IsSymbol label, Row.Cons label type_ rest Aria, ToBinding value type_, AriaValue type_) => Prefixed False True isEvent kind label value where
  prefixed = bindingProp (reflectSymbol (Proxy @label)) ariaValue

instance prefixedEvent :: (IsSymbol label, TypeEquals value (Event -> DispatchFor s)) => Prefixed False False True kind label value where
  prefixed callback = eventProp (reflectSymbol (Proxy @label)) (dispatch <<< to callback)

instance prefixedAttribute :: Attribute kind label value => Prefixed False False False kind label value where
  prefixed = attribute @kind @label

class Supports :: Type -> Symbol -> Constraint
class Supports kind label

instance Row.Cons label type_ rest row => Supports (Typed row) label
instance Supports Untyped label

class ElementType :: Type -> Type -> Constraint
class ElementType kind element | kind -> element

instance Row.Cons "$element" element rest row => ElementType (Typed row) element
instance ElementType Untyped Element

class Attribute :: Type -> Symbol -> Type -> Constraint
class Attribute kind label value where
  attribute :: value -> Prop ()

instance attributeSafeUrlHref :: (Row.Cons "href" String rest row, ToBinding value SafeUrl) => Attribute (Typed row) "href" value where
  attribute = bindingProp (attributeName "href") href
else instance attributeSafeUrlSrc :: (Row.Cons "src" String rest row, ToBinding value SafeUrl) => Attribute (Typed row) "src" value where
  attribute = bindingProp (attributeName "src") href
else instance attributeSafeUrlAction :: (Row.Cons "action" String rest row, ToBinding value SafeUrl) => Attribute (Typed row) "action" value where
  attribute = bindingProp (attributeName "action") href
else instance attributeSafeUrlFormAction :: (Row.Cons "formAction" String rest row, ToBinding value SafeUrl) => Attribute (Typed row) "formAction" value where
  attribute = bindingProp (attributeName "formAction") href
else instance attributeSafeUrlCite :: (Row.Cons "cite" String rest row, ToBinding value SafeUrl) => Attribute (Typed row) "cite" value where
  attribute = bindingProp (attributeName "cite") href
else instance attributeSafeUrlData :: (Row.Cons "data" String rest row, ToBinding value SafeUrl) => Attribute (Typed row) "data" value where
  attribute = bindingProp (attributeName "data") href
else instance attributeSafeUrlPoster :: (Row.Cons "poster" String rest row, ToBinding value SafeUrl) => Attribute (Typed row) "poster" value where
  attribute = bindingProp (attributeName "poster") href
else instance attributeSafeUrlManifest :: (Row.Cons "manifest" String rest row, ToBinding value SafeUrl) => Attribute (Typed row) "manifest" value where
  attribute = bindingProp (attributeName "manifest") href
else instance attributeSafeUrlUseMap :: (Row.Cons "useMap" String rest row, ToBinding value SafeUrl) => Attribute (Typed row) "useMap" value where
  attribute = bindingProp (attributeName "useMap") href
else instance attributeSafeUrlLongDesc :: (Row.Cons "longDesc" String rest row, ToBinding value SafeUrl) => Attribute (Typed row) "longDesc" value where
  attribute = bindingProp (attributeName "longDesc") href
else instance attributeTyped :: (IsSymbol label, Row.Cons label type_ rest row, RowField type_ value) => Attribute (Typed row) label value where
  attribute = field @type_ (reflectSymbol (Proxy @label))

instance attributeUntyped :: (IsSymbol label, UntypedField value) => Attribute Untyped label value where
  attribute = untypedField (reflectSymbol (Proxy @label))

-- | A row field: an event handler for event types, otherwise an attribute
-- | value or an accessor of one.
class RowField :: Type -> Type -> Constraint
class RowField type_ value where
  field :: String -> value -> Prop ()

instance rowFieldEvent :: TypeEquals value (Event -> DispatchFor s) => RowField Event value where
  field label = handler label <<< to
else instance rowFieldMouseEvent :: TypeEquals value (MouseEvent -> DispatchFor s) => RowField MouseEvent value where
  field label = handler label <<< to
else instance rowFieldKeyboardEvent :: TypeEquals value (KeyboardEvent -> DispatchFor s) => RowField KeyboardEvent value where
  field label = handler label <<< to
else instance rowFieldFocusEvent :: TypeEquals value (FocusEvent -> DispatchFor s) => RowField FocusEvent value where
  field label = handler label <<< to
else instance rowFieldPointerEvent :: TypeEquals value (PointerEvent -> DispatchFor s) => RowField PointerEvent value where
  field label = handler label <<< to
else instance rowFieldDragEvent :: TypeEquals value (DragEvent -> DispatchFor s) => RowField DragEvent value where
  field label = handler label <<< to
else instance rowFieldTouchEvent :: TypeEquals value (TouchEvent -> DispatchFor s) => RowField TouchEvent value where
  field label = handler label <<< to
else instance rowFieldClipboardEvent :: TypeEquals value (ClipboardEvent -> DispatchFor s) => RowField ClipboardEvent value where
  field label = handler label <<< to
else instance rowFieldWheelEvent :: TypeEquals value (WheelEvent -> DispatchFor s) => RowField WheelEvent value where
  field label = handler label <<< to
else instance rowFieldAttribute :: (ToBinding value type_, AttrValue type_) => RowField type_ value where
  field label = bindingProp (attributeName label) toAttrValue

handler :: forall s event. String -> (event -> DispatchFor s) -> Prop ()
handler label callback = eventProp (eventName label) (dispatch <<< callback)

-- | On an untyped element, functions are event handlers (label them `onX`)
-- | and anything else is an attribute named exactly as the label.
class UntypedField :: Type -> Constraint
class UntypedField value where
  untypedField :: String -> value -> Prop ()

instance untypedFieldEvent :: TypeEquals result (DispatchFor s) => UntypedField (event -> result) where
  untypedField label = eventProp label <<< map (dispatch <<< to)
else instance untypedFieldAttribute :: (ToBinding value a, AttrValue a) => UntypedField value where
  untypedField label = bindingProp label toAttrValue

-- | `class`: a string (or accessor), or a record of classes to toggles.
class ClassValue :: Type -> Constraint
class ClassValue value where
  classValue :: value -> Prop ()

instance classValueRecord :: (RL.RowToList classes list, Toggles list classes) => ClassValue (Record classes) where
  classValue = let converters = toggles @list in \record -> propsProp (map (_ $ record) converters)
else instance classValueText :: ToBinding value String => ClassValue value where
  classValue = bindingProp "class" identity

class Toggles :: RL.RowList Type -> Row Type -> Constraint
class Toggles list classes where
  toggles :: Array (Record classes -> Prop ())

instance Toggles RL.Nil classes where
  toggles = []

instance (IsSymbol label, ToBinding value Boolean, Toggles rest classes) => Toggles (RL.Cons label value rest) classes where
  toggles =
    let
      name = reflectSymbol (Proxy @label)
      convert = bindingProp "class" (Object.singleton name)
    in
      Array.cons (\record -> convert (unsafeGet name record :: value)) (toggles @rest)

-- | `style`: CSS text (or an accessor), or a record of CSS properties.
class StyleValue :: Type -> Constraint
class StyleValue value where
  styleValue :: value -> Prop ()

instance styleValueRecord :: (RL.RowToList properties list, StyleEntries list properties) => StyleValue (Record properties) where
  styleValue = let converters = styleEntries @list in \record -> propsProp (map (_ $ record) converters)
else instance styleValueText :: ToBinding value String => StyleValue value where
  styleValue = bindingProp "style" identity

class StyleEntries :: RL.RowList Type -> Row Type -> Constraint
class StyleEntries list properties where
  styleEntries :: Array (Record properties -> Prop ())

instance StyleEntries RL.Nil properties where
  styleEntries = []

instance (IsSymbol label, ToBinding value String, StyleEntries rest properties) => StyleEntries (RL.Cons label value rest) properties where
  styleEntries =
    let
      name = reflectSymbol (Proxy @label)
      convert = bindingProp "style" (Object.singleton name)
    in
      Array.cons (\record -> convert (unsafeGet name record :: value)) (styleEntries @rest)

class StartsWith :: Symbol -> Symbol -> Boolean -> Constraint
class StartsWith prefix symbol result | prefix symbol -> result

instance StartsWith "" symbol True
else instance StartsWith prefix "" False
else instance
  ( Symbol.Cons prefixHead prefixTail prefix
  , Symbol.Cons symbolHead symbolTail symbol
  , StartsWithChar prefixHead prefixTail symbolHead symbolTail result
  ) =>
  StartsWith prefix symbol result

class StartsWithChar :: Symbol -> Symbol -> Symbol -> Symbol -> Boolean -> Constraint
class StartsWithChar prefixHead prefixTail symbolHead symbolTail result | prefixHead prefixTail symbolHead symbolTail -> result

instance StartsWith prefixTail symbolTail result => StartsWithChar char prefixTail char symbolTail result
else instance StartsWithChar prefixHead prefixTail symbolHead symbolTail False

dispatch :: forall s. DispatchFor s -> Effect Unit
dispatch (Dispatch action) = action
