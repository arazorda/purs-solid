-- | How attribute values are handed to the DOM.
module Solid.DOM.AttrValue
  ( class AttrValue
  , toAttrValue
  , SvgValue
  ) where

import Prelude

import DOM.HTML.Indexed.AutocompleteType (AutocompleteType, renderAutocompleteType)
import DOM.HTML.Indexed.ButtonType (ButtonType, renderButtonType)
import DOM.HTML.Indexed.CrossOriginValue (CrossOriginValue, renderCrossOriginValue)
import DOM.HTML.Indexed.DirValue (DirValue, renderDirValue)
import DOM.HTML.Indexed.FormMethod (FormMethod, renderFormMethod)
import DOM.HTML.Indexed.InputAcceptType (InputAcceptType, renderInputAcceptType)
import DOM.HTML.Indexed.InputType (InputType, renderInputType)
import DOM.HTML.Indexed.KindValue (KindValue, renderKindValue)
import DOM.HTML.Indexed.MenuType (MenuType, renderMenuType)
import DOM.HTML.Indexed.MenuitemType (MenuitemType, renderMenuitemType)
import DOM.HTML.Indexed.OrderedListType (OrderedListType, renderOrderedListType)
import DOM.HTML.Indexed.PreloadValue (PreloadValue, renderPreloadValue)
import DOM.HTML.Indexed.ScopeValue (ScopeValue, renderScopeValue)
import DOM.HTML.Indexed.StepValue (StepValue, renderStepValue)
import DOM.HTML.Indexed.WrapValue (WrapValue, renderWrapValue)
import Data.DateTime (DateTime(..), day, hour, millisecond, minute, month, second, year)
import Data.Enum (fromEnum)
import Data.MediaType (MediaType)
import Data.String as String
import Foreign (Foreign, unsafeToForeign)

-- | Marker type for SVG attributes that accept a `String`, `Int`, or `Number`.
-- | Note: passing a bare `Nothing` to an `SvgValue` prop requires a type
-- | annotation (e.g. `Nothing :: Maybe Int`) because `SvgValue` accepts
-- | multiple concrete types.
data SvgValue

class AttrValue a where
  toAttrValue :: a -> Foreign

instance AttrValue String where
  toAttrValue = unsafeToForeign

instance AttrValue Boolean where
  toAttrValue = unsafeToForeign

instance AttrValue Int where
  toAttrValue = unsafeToForeign

instance AttrValue Number where
  toAttrValue = unsafeToForeign

instance AttrValue DateTime where
  toAttrValue = unsafeToForeign <<< renderDateTime

instance AttrValue MediaType where
  toAttrValue = unsafeToForeign

instance AttrValue AutocompleteType where
  toAttrValue = unsafeToForeign <<< renderAutocompleteType

instance AttrValue ButtonType where
  toAttrValue = unsafeToForeign <<< renderButtonType

instance AttrValue CrossOriginValue where
  toAttrValue = unsafeToForeign <<< renderCrossOriginValue

instance AttrValue DirValue where
  toAttrValue = unsafeToForeign <<< renderDirValue

instance AttrValue FormMethod where
  toAttrValue = unsafeToForeign <<< renderFormMethod

instance AttrValue InputAcceptType where
  toAttrValue = unsafeToForeign <<< renderInputAcceptType

instance AttrValue InputType where
  toAttrValue = unsafeToForeign <<< renderInputType

instance AttrValue KindValue where
  toAttrValue = unsafeToForeign <<< renderKindValue

instance AttrValue MenuType where
  toAttrValue = unsafeToForeign <<< renderMenuType

instance AttrValue MenuitemType where
  toAttrValue = unsafeToForeign <<< renderMenuitemType

instance AttrValue OrderedListType where
  toAttrValue = unsafeToForeign <<< renderOrderedListType

instance AttrValue PreloadValue where
  toAttrValue = unsafeToForeign <<< renderPreloadValue

instance AttrValue ScopeValue where
  toAttrValue = unsafeToForeign <<< renderScopeValue

instance AttrValue StepValue where
  toAttrValue = unsafeToForeign <<< renderStepValue

instance AttrValue WrapValue where
  toAttrValue = unsafeToForeign <<< renderWrapValue

renderDateTime :: DateTime -> String
renderDateTime (DateTime date time) =
  pad 4 (fromEnum (year date)) <> "-" <> pad 2 (fromEnum (month date)) <> "-" <> pad 2 (fromEnum (day date))
    <> "T"
    <> pad 2 (fromEnum (hour time))
    <> ":"
    <> pad 2 (fromEnum (minute time))
    <> ":"
    <> pad 2 (fromEnum (second time))
    <> case fromEnum (millisecond time) of
      0 -> ""
      ms -> "." <> pad 3 ms
  where
  pad width n =
    let
      sign = if n < 0 then "-" else ""
      text = show (if n < 0 then negate n else n)
      missing = width - String.length text
    in
      sign <> (if missing > 0 then repeatZero missing else "") <> text

  repeatZero = case _ of
    1 -> "0"
    2 -> "00"
    3 -> "000"
    _ -> ""
