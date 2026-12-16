-- | Solid components written in JavaScript, declared with their props as a row:
-- |
-- | ```js
-- | // Picker.js
-- | export { DatePicker as datePicker } from "some-solid-library";
-- | ```
-- | ```purescript
-- | foreign import datePicker
-- |   :: JsComponent
-- |        ( value :: Accessor String
-- |        , onChange :: Callback String
-- |        , placeholder :: Maybe String
-- |        , children :: JSX
-- |        )
-- |
-- | picker = jsElement datePicker { value: date, onChange: callback Codec.string (Event.handler handleDate), children: text "Pick" }
-- | ```
-- |
-- | Fields are converted (top level only):
-- | - `Accessor a`, `JSX`, `Array JSX`: getters, read reactively
-- | - Callback and Renderer decode incoming JavaScript values.
-- | - `Maybe a`: value or `undefined` (the component's default applies)
-- | Only a Maybe prop can be left out, as if it were `Nothing`.
-- | - anything else as is (use `EffectFn2`.. for more arguments, `Nullable` for `null`)
module Solid.Component.JS
  ( JsComponent
  , jsElement
  , Callback
  , callback
  , Renderer
  , renderer
  , class OptionalFields
  , JsValue
  , class ToJsValue
  , toJsValue
  , class ToJsProp
  , toJsProp
  , class ToJsProps
  , jsPropEntries
  ) where

import Prelude

import Data.Argonaut.Core (Json)
import Data.Array as Array
import Data.Either (Either)
import Data.Function.Uncurried (runFn2)
import Data.Maybe (Maybe, maybe)
import Data.Symbol (class IsSymbol, reflectSymbol)
import Effect (Effect)
import Effect.Aff (Aff)
import Effect.Uncurried (EffectFn1, mkEffectFn1)
import Prim.Row as Row
import Prim.RowList (class RowToList, RowList)
import Prim.RowList as RL
import Prim.TypeError (class Fail, Text)
import Record.Unsafe (unsafeGet)
import Solid.Codec (Codec, decode)
import Solid.Internal.Scope (Cleanup, Dispatch, DispatchFor(..), EventFor, Load, Managed, Sink)
import Solid.Internal.Setup (Owned, SetupFor)
import Solid.Internal.Tracked (Accessor, Async, Memo(..))
import Solid.Internal.View (JSX, JsPropEntry, Realized, View, fragment, jsPropsComponentElement, realize)
import Type.Proxy (Proxy(..))
import Unsafe.Coerce (unsafeCoerce)

foreign import data JsComponent :: Row Type -> Type

jsElement
  :: forall props given missing rl absent
   . Row.Union given missing props
  => RowToList missing absent
  => OptionalFields absent
  => RowToList given rl
  => ToJsProps rl given
  => JsComponent props
  -> { | given }
  -> JSX
jsElement component props = runFn2 jsPropsComponentElement component (jsPropEntries (Proxy :: Proxy rl) props)

class OptionalFields :: RowList Type -> Constraint
class OptionalFields fields

instance OptionalFields RL.Nil
instance OptionalFields rest => OptionalFields (RL.Cons label (Maybe a) rest)

foreign import data JsValue :: Type

foreign import undefinedValue :: JsValue
foreign import tagCallback :: forall a. EffectFn1 a Unit -> JsValue
foreign import lazyRealize :: (JSX -> Realized) -> JSX -> Accessor Realized

newtype Callback (a :: Type) = Callback (Json -> Dispatch)

type role Callback nominal

callback :: forall a. Codec a -> (Either String a -> Dispatch) -> Callback a
callback codec respond = Callback (respond <<< decode codec)

newtype Renderer (a :: Type) = Renderer (Json -> JSX)

type role Renderer nominal

renderer :: forall a. Codec a -> (Either String a -> JSX) -> Renderer a
renderer codec render = Renderer (render <<< decode codec)

class ToJsValue a where
  toJsValue :: a -> JsValue

instance ToJsValue a => ToJsValue (Maybe a) where
  toJsValue = maybe undefinedValue toJsValue
else instance Fail (Text "JSX can only be passed as a prop of its own (a field of type JSX, Array JSX or Accessor JSX).") => ToJsValue (View env) where
  toJsValue = unsafeCoerce
else instance Fail (Text "Pass Accessor as a top-level JS prop, not nested inside another value.") => ToJsValue (Accessor a) where
  toJsValue = unsafeCoerce
else instance Fail (Text "Render Async props inside Control.await.") => ToJsValue (Async a) where
  toJsValue = unsafeCoerce
else instance Fail (Text "Pass Memo as a top-level JS prop, not nested inside another value.") => ToJsValue (Memo s f a) where
  toJsValue = unsafeCoerce
else instance Fail (Text "Use callback or renderer with an input codec instead of passing Effect to JavaScript.") => ToJsValue (Effect a) where
  toJsValue = unsafeCoerce
else instance Fail (Text "Use callback or renderer with an input codec instead of passing Aff to JavaScript.") => ToJsValue (Aff a) where
  toJsValue = unsafeCoerce
else instance Fail (Text "Cannot pass reactive setup or phase actions directly to JavaScript.") => ToJsValue (SetupFor env a) where
  toJsValue = unsafeCoerce
else instance Fail (Text "Cannot pass reactive setup or phase actions directly to JavaScript.") => ToJsValue (Owned s a) where
  toJsValue = unsafeCoerce
else instance Fail (Text "Cannot pass reactive setup or phase actions directly to JavaScript.") => ToJsValue (EventFor s a) where
  toJsValue = unsafeCoerce
else instance Fail (Text "Cannot pass reactive setup or phase actions directly to JavaScript.") => ToJsValue (DispatchFor s) where
  toJsValue = unsafeCoerce
else instance Fail (Text "Cannot pass reactive setup or phase actions directly to JavaScript.") => ToJsValue (Sink a) where
  toJsValue = unsafeCoerce
else instance Fail (Text "Cannot pass reactive setup or phase actions directly to JavaScript.") => ToJsValue (Cleanup a) where
  toJsValue = unsafeCoerce
else instance Fail (Text "Cannot pass reactive setup or phase actions directly to JavaScript.") => ToJsValue (Managed phase a) where
  toJsValue = unsafeCoerce
else instance Fail (Text "Cannot pass reactive setup or phase actions directly to JavaScript.") => ToJsValue (Load a) where
  toJsValue = unsafeCoerce
else instance ToJsValue (Renderer a) where
  toJsValue (Renderer render) = unsafeCoerce \a -> realize (render a)
else instance ToJsValue (Callback a) where
  toJsValue (Callback respond) = tagCallback (mkEffectFn1 \a -> case respond a of Dispatch run -> run)
else instance Fail (Text "Use callback or renderer with an input codec for JavaScript functions.") => ToJsValue (a -> b) where
  toJsValue = unsafeCoerce
else instance ToJsValue a => ToJsValue (Array a) where
  toJsValue = unsafeCoerce <<< map toJsValue
else instance ToJsValue a where
  toJsValue = unsafeCoerce

class ToJsProp a where
  toJsProp :: String -> a -> JsPropEntry

instance ToJsProp JSX where
  toJsProp key content = getter key (lazyRealize realize content)
else instance ToJsProp (Array JSX) where
  toJsProp key content = getter key (lazyRealize realize (fragment content))
else instance ToJsProp (Accessor JSX) where
  toJsProp key content = getter key (realize <$> content)
else instance ToJsProp (Memo s Accessor JSX) where
  toJsProp key (Memo content) = getter key (realize <$> content)
else instance ToJsValue a => ToJsProp (Accessor a) where
  toJsProp key read = getter key (toJsValue <$> read)
else instance ToJsValue a => ToJsProp (Memo s Accessor a) where
  toJsProp key (Memo read) = getter key (toJsValue <$> read)
else instance Fail (Text "Render Async props inside Control.await") => ToJsProp (Async a) where
  toJsProp _ = unsafeCoerce
else instance Fail (Text "Render Async props inside Control.await") => ToJsProp (Memo s Async a) where
  toJsProp _ = unsafeCoerce
else instance ToJsValue a => ToJsProp a where
  toJsProp key value = unsafeCoerce { key, value: toJsValue value }

getter :: forall a. String -> Accessor a -> JsPropEntry
getter key read = unsafeCoerce { key, get: read }

class ToJsProps :: RowList Type -> Row Type -> Constraint
class ToJsProps rl props where
  jsPropEntries :: Proxy rl -> { | props } -> Array JsPropEntry

instance ToJsProps RL.Nil props where
  jsPropEntries _ _ = []

instance
  ( IsSymbol label
  , Row.Cons label a rest props
  , ToJsProp a
  , ToJsProps tail props
  ) =>
  ToJsProps (RL.Cons label a tail) props where
  jsPropEntries _ props =
    Array.cons (toJsProp key (unsafeGet key props :: a)) (jsPropEntries (Proxy :: Proxy tail) props)
    where
    key = reflectSymbol (Proxy :: Proxy label)
