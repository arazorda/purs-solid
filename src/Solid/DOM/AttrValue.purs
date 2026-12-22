-- | How attribute values are handed to the DOM.
module Solid.DOM.AttrValue
  ( class AttrValue
  , toAttrValue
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
import DOM.HTML.Indexed.OrderedListType (OrderedListType, renderOrderedListType)
import DOM.HTML.Indexed.PreloadValue (PreloadValue, renderPreloadValue)
import DOM.HTML.Indexed.ScopeValue (ScopeValue, renderScopeValue)
import DOM.HTML.Indexed.StepValue (StepValue, renderStepValue)
import DOM.HTML.Indexed.WrapValue (WrapValue, renderWrapValue)
import Data.MediaType (MediaType)
import Foreign (Foreign, unsafeToForeign)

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
