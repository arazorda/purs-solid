module Site.Examples
  ( Example
  , examples
  , examplesPage
  , examplePage
  ) where

import Prelude

import Data.Array (find)
import Data.Maybe (maybe)
import Examples.SolidSite.Actions as Actions
import Examples.SolidSite.Async as Async
import Examples.SolidSite.Projections as Projections
import Examples.SolidSite.Sierpinski as Sierpinski
import Examples.SolidSite.Stores as Stores
import Examples.TodoMVC as TodoMVC
import Site.View (page, repo, sample)
import Solid.DOM.HTML as H
import Solid.JSX (JSX, reactive)
import Solid.Router (href)
import Solid.Signal (Accessor)

type Example = { path :: String, title :: String, about :: String, source :: String, region :: String, view :: JSX }

examples :: Array Example
examples =
  [ example "todo" "TodoMVC" "TodoMVC" "ex-todo" TodoMVC.todoApp
      "Optimistic todos over a slow storage that fails a third of the saves. A failed row stays, with a button to retry it."
  , example "async" "Async selects" "SolidSite/Async" "ex-async" Async.app
      "The cities depend on the state. Pick another state: the current selection stays until its cities have loaded."
  , example "stores" "Shopping cart" "SolidSite/Stores" "ex-stores" Stores.app
      "A store that updates one text node per change. Remove everything to see the fallback."
  , example "projections" "Selection" "SolidSite/Projections" "ex-projections" Projections.app
      "Of 1,000 rows, a click updates the two whose selection changed."
  , example "actions" "Optimistic actions" "SolidSite/Actions" "ex-actions" Actions.app
      "Changes show at once and take a second to save. Make the next save fail to see one roll back."
  , example "sierpinski" "Sierpinski triangle" "SolidSite/Sierpinski" "ex-sierpinski" Sierpinski.app
      "729 dots count together over 364 slow async values, while the triangle keeps moving at 60 frames per second."
  ]
  where
  example name title source region view about =
    { path: href @"/examples/:name" { name }, title, about, source: repo <> "/tree/main/examples/src/" <> source, region, view }

examplesPage :: JSX
examplesPage = page { path: "/examples", title: "Examples", description: "Solid 2's demos in PureScript, running live." } $ H.main {}
  [ H.h1 {} "Examples"
  , H.p { class: "lead" } "Solid 2's own demos, rebuilt in PureScript."
  , H.div { class: "grid" } $ examples <#> \{ path, title, about } ->
      H.article { class: "panel" } [ H.h3 {} [ H.a { href: path } title ], H.p {} about ]
  ]

examplePage :: Accessor String -> JSX
examplePage name = reactive $ name <#> \current ->
  maybe (H.main {} [ H.h1 {} "Not found" ]) show' (find (\{ path } -> path == href @"/examples/:name" { name: current }) examples)
  where
  show' { path, title, about, source, region, view } = page { path, title, description: about } $ H.main {}
    [ H.nav { class: "pills", "aria-label": "Examples" } (examples <#> \other -> H.a { href: other.path } other.title)
    , H.h1 {} title
    , H.p { class: "lead" } about
    , H.div { class: "panel", id: "example" } [ view ]
    , sample region
    , H.p {} [ H.a { href: source } "Full source" ]
    ]
