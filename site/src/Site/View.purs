module Site.View
  ( repo
  , pursuit
  , origin
  , page
  , prose
  , sample
  , code
  ) where

import Prelude

import Data.Array (mapWithIndex)
import Data.Int (odd)
import Data.Maybe (fromMaybe)
import Data.String (Pattern(..), Replacement(..), replaceAll, split, stripPrefix)
import Solid.DOM.HTML as H
import Solid.JSX (JSX, fragment, text)
import Solid.Meta as Meta

repo :: String
repo = "https://github.com/arazorda/purs-solid"

pursuit :: String
pursuit = "https://pursuit.purescript.org/packages/purescript-purs-solid"

origin :: String
origin = "https://purs-solid.vercel.app"

ogImage :: String -> String
ogImage path = origin <> "/og/" <> slug <> ".png"
  where
  slug = case path of
    "/" -> "home"
    other -> replaceAll (Pattern "/") (Replacement "-") (fromMaybe other (stripPrefix (Pattern "/") other))

page :: { path :: String, title :: String, description :: String } -> JSX -> JSX
page { path, title, description } content = fragment
  [ Meta.head
      [ Meta.title fullTitle
      , Meta.meta { name: "description", content: description }
      , Meta.link { rel: "canonical", href: url }
      , Meta.meta { property: "og:type", content: "website" }
      , Meta.meta { property: "og:site_name", content: "purs-solid" }
      , Meta.meta { property: "og:title", content: fullTitle }
      , Meta.meta { property: "og:description", content: description }
      , Meta.meta { property: "og:url", content: url }
      , Meta.meta { property: "og:image", content: image }
      , Meta.meta { property: "og:image:type", content: "image/png" }
      , Meta.meta { property: "og:image:width", content: "1200" }
      , Meta.meta { property: "og:image:height", content: "630" }
      , Meta.meta { property: "og:image:alt", content: fullTitle <> " — " <> description }
      , Meta.meta { name: "twitter:card", content: "summary_large_image" }
      , Meta.meta { name: "twitter:title", content: fullTitle }
      , Meta.meta { name: "twitter:description", content: description }
      , Meta.meta { name: "twitter:image", content: image }
      ]
  , content
  ]
  where
  fullTitle = title <> " · purs-solid"
  url = origin <> path
  image = ogImage path

-- | Text with `code` in backticks.
prose :: String -> JSX
prose = fragment <<< mapWithIndex (\i -> if odd i then H.code {} else text) <<< split (Pattern "`")

-- | A region of the site's or the examples' source.
sample :: String -> JSX
sample name = code $ fragment $ tokens name <#> \{ kind, value } -> H.span { class: kind } value

code :: JSX -> JSX
code content = H.pre { class: "code" } [ H.code {} [ content ] ]

foreign import tokens :: String -> Array { kind :: String, value :: String }
