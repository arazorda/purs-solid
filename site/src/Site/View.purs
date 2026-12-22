module Site.View
  ( repo
  , pursuit
  , page
  , prose
  , sample
  , code
  ) where

import Prelude

import Data.Array (mapWithIndex)
import Data.Int (odd)
import Data.String (Pattern(..), split)
import Solid.DOM.HTML as H
import Solid.JSX (JSX, fragment, text)
import Solid.Meta as Meta

repo :: String
repo = "https://github.com/arazorda/purs-solid"

pursuit :: String
pursuit = "https://pursuit.purescript.org/packages/purescript-purs-solid"

page :: { title :: String, description :: String } -> JSX -> JSX
page { title, description } content = fragment
  [ Meta.title (title <> " · purs-solid"), Meta.meta { name: "description", content: description }, content ]

-- | Text with `code` in backticks.
prose :: String -> JSX
prose = fragment <<< mapWithIndex (\i -> if odd i then H.code {} else text) <<< split (Pattern "`")

-- | A region of the site's or the examples' source.
sample :: String -> JSX
sample name = code $ fragment $ tokens name <#> \{ kind, value } -> H.span { class: kind } value

code :: JSX -> JSX
code content = H.pre { class: "code" } [ H.code {} [ content ] ]

foreign import tokens :: String -> Array { kind :: String, value :: String }
