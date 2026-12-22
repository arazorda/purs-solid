-- | The `aria-*` attributes elements accept. Attributes with a fixed set of
-- | tokens, such as `aria-live` or `aria-checked`, are strings.
module Solid.DOM.Aria where

type Aria =
  ( "aria-activedescendant" :: String
  , "aria-atomic" :: Boolean
  , "aria-autocomplete" :: String
  , "aria-busy" :: Boolean
  , "aria-checked" :: String
  , "aria-colcount" :: Int
  , "aria-colindex" :: Int
  , "aria-colspan" :: Int
  , "aria-controls" :: String
  , "aria-current" :: String
  , "aria-describedby" :: String
  , "aria-description" :: String
  , "aria-details" :: String
  , "aria-disabled" :: Boolean
  , "aria-errormessage" :: String
  , "aria-expanded" :: Boolean
  , "aria-flowto" :: String
  , "aria-haspopup" :: String
  , "aria-hidden" :: Boolean
  , "aria-invalid" :: String
  , "aria-keyshortcuts" :: String
  , "aria-label" :: String
  , "aria-labelledby" :: String
  , "aria-level" :: Int
  , "aria-live" :: String
  , "aria-modal" :: Boolean
  , "aria-multiline" :: Boolean
  , "aria-multiselectable" :: Boolean
  , "aria-orientation" :: String
  , "aria-owns" :: String
  , "aria-placeholder" :: String
  , "aria-posinset" :: Int
  , "aria-pressed" :: String
  , "aria-readonly" :: Boolean
  , "aria-relevant" :: String
  , "aria-required" :: Boolean
  , "aria-roledescription" :: String
  , "aria-rowcount" :: Int
  , "aria-rowindex" :: Int
  , "aria-rowspan" :: Int
  , "aria-selected" :: Boolean
  , "aria-setsize" :: Int
  , "aria-sort" :: String
  , "aria-valuemax" :: Number
  , "aria-valuemin" :: Number
  , "aria-valuenow" :: Number
  , "aria-valuetext" :: String
  )
