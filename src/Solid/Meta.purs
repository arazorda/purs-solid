-- | Document head tags. Render them anywhere: they end up in `<head>`, and the
-- | last one of each kind wins. Props are the element's, plus `key`, which
-- | tells apart several tags of one kind. Use `head` to group tags into one
-- | replacement set (e.g. several `og:image` tags per page).
module Solid.Meta
  ( head
  , title
  , base
  , meta
  , link
  , style
  , script
  , externalScript
  ) where

import DOM.HTML.Indexed as I
import DOM.HTML.Indexed.CrossOriginValue (CrossOriginValue)
import Data.Function.Uncurried (Fn3, runFn3)
import Solid.DOM (class Props, TrustedHtml)
import Solid.Internal.Props (Prop, applyProps)
import Solid.JSX (class Binding, JSX, text)
import Unsafe.Coerce (unsafeCoerce)

type MetaProps =
  ( key :: String
  , itemProp :: String
  , media :: String
  , property :: String
  | I.HTMLmeta
  )

type LinkProps =
  ( key :: String
  , as :: String
  , blocking :: String
  , color :: String
  , disabled :: Boolean
  , fetchPriority :: String
  , imageSizes :: String
  , imageSrcSet :: String
  , integrity :: String
  , nonce :: String
  , referrerPolicy :: String
  | I.HTMLlink
  )

type StyleProps =
  ( key :: String
  , blocking :: String
  , nonce :: String
  | I.HTMLstyle
  )

type ScriptProps =
  ( key :: String
  , blocking :: String
  , crossOrigin :: CrossOriginValue
  , fetchPriority :: String
  , integrity :: String
  , noModule :: Boolean
  , nonce :: String
  , referrerPolicy :: String
  | I.HTMLscript
  )

-- | Groups its child head tags into one replacement set: same-identity tags
-- | within the group coexist, and a later group replaces an earlier one per
-- | identity wholesale.
foreign import head :: Array JSX -> JSX

title :: forall v. Binding v String => v -> JSX
title value = runFn3 tagImpl titleComponent [] [ text value ]

base :: forall props. Props I.HTMLbase props => Record props -> JSX
base record = runFn3 tagImpl baseComponent (applyProps @I.HTMLbase record) []

meta :: forall props. Props MetaProps props => Record props -> JSX
meta record = runFn3 tagImpl metaComponent (applyProps @MetaProps record) []

link :: forall props. Props LinkProps props => Record props -> JSX
link record = runFn3 tagImpl linkComponent (applyProps @LinkProps record) []

style :: forall props. Props StyleProps props => Record props -> TrustedHtml -> JSX
style record content = runFn3 tagImpl styleComponent (applyProps @StyleProps record) [ raw content ]

script :: forall props. Props ScriptProps props => Record props -> TrustedHtml -> JSX
script record content = runFn3 tagImpl scriptComponent (applyProps @ScriptProps record) [ raw content ]

-- | An external `<script>` without inline content.
externalScript :: forall props. Props ScriptProps props => Record props -> JSX
externalScript record = runFn3 tagImpl scriptComponent (applyProps @ScriptProps record) []

-- A `</script>` in the content would end the tag, hence `TrustedHtml`.
raw :: TrustedHtml -> JSX
raw content = text (unsafeCoerce content :: String)

foreign import data MetaComponent :: Type

foreign import baseComponent :: MetaComponent
foreign import titleComponent :: MetaComponent
foreign import metaComponent :: MetaComponent
foreign import linkComponent :: MetaComponent
foreign import styleComponent :: MetaComponent
foreign import scriptComponent :: MetaComponent
foreign import tagImpl :: Fn3 MetaComponent (Array Prop) (Array JSX) JSX
