-- | Document head tags. Render them anywhere: they end up in `<head>`, and the
-- | last one of each kind wins. Props are the element's, plus `key`, which
-- | tells apart several tags of one kind.
module Solid.Meta
  ( title
  , meta
  , link
  , style
  , script
  ) where

import DOM.HTML.Indexed as I
import Data.Function.Uncurried (Fn3, runFn3)
import Solid.DOM (class Props, TrustedHtml)
import Solid.Internal.Props (Prop, applyProps)
import Solid.JSX (class Binding, JSX, text)
import Unsafe.Coerce (unsafeCoerce)

title :: forall v. Binding v String => v -> JSX
title value = runFn3 tagImpl titleComponent [] [ text value ]

meta :: forall props. Props (key :: String | I.HTMLmeta) props => Record props -> JSX
meta record = runFn3 tagImpl metaComponent (applyProps @(key :: String | I.HTMLmeta) record) []

link :: forall props. Props (key :: String | I.HTMLlink) props => Record props -> JSX
link record = runFn3 tagImpl linkComponent (applyProps @(key :: String | I.HTMLlink) record) []

style :: forall props. Props (key :: String | I.HTMLstyle) props => Record props -> TrustedHtml -> JSX
style record content = runFn3 tagImpl styleComponent (applyProps @(key :: String | I.HTMLstyle) record) [ raw content ]

script :: forall props. Props (key :: String | I.HTMLscript) props => Record props -> TrustedHtml -> JSX
script record content = runFn3 tagImpl scriptComponent (applyProps @(key :: String | I.HTMLscript) record) [ raw content ]

-- A `</script>` in the content would end the tag, hence `TrustedHtml`.
raw :: TrustedHtml -> JSX
raw content = text (unsafeCoerce content :: String)

foreign import data MetaComponent :: Type

foreign import titleComponent :: MetaComponent
foreign import metaComponent :: MetaComponent
foreign import linkComponent :: MetaComponent
foreign import styleComponent :: MetaComponent
foreign import scriptComponent :: MetaComponent
foreign import tagImpl :: Fn3 MetaComponent (Array Prop) (Array JSX) JSX
