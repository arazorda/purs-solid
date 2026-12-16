module Site.Samples.Elements where

import Prelude
import Solid.Refined (urlOrHash)

import DOM.HTML.Indexed.InputType (InputType(..))
import Data.Maybe as Maybe
import Solid.JSX as View
import Solid.DOM (customElement, html)
import Solid.DOM.Aria as Aria
import Solid.DOM.HTML as H
import Solid.DOM.SVG as S
import Solid.Event as Event
import Solid.JSX (JSX, text)
import Solid.Sanitize (sanitize)
import Solid.Scope as Scope
import Solid.Signal (Accessor, Binding, bindingValue)
import Web.UIEvent.KeyboardEvent as KeyboardEvent

-- region elements
card :: Accessor String -> Accessor Boolean -> JSX
card title selected =
  H.article { class: { card: true, selected }, "data-testid": "card" }
    [ H.h2 {} title
    , H.a { href: urlOrHash "/docs", title } "Read more"
    , H.img { src: urlOrHash "/logo.svg", alt: "" }
    ]

-- endregion

-- region fields
search :: Binding String -> (String -> Event.Event Unit) -> JSX
search query submit =
  H.div { role: "search" }
    [ H.input
        { type: InputSearch
        , "aria-label": "Search the docs"
        , bindValue: query
        , ref: Scope.select
        , onKeyDown: Event.handle (bindingValue query) \value event ->
            when (KeyboardEvent.key event == "Enter") (submit value)
        }
    , H.p { style: { color: "gray", "font-size": "0.9em" } } "Press Enter"
    , H.div { "aria-live": Aria.Polite } (html (sanitize "<b>formatted text</b>"))
    ]

-- endregion

-- region custom-element
widget :: JSX
widget =
  Maybe.fromMaybe View.empty $ customElement "my-widget" { "data-label": "Hi", onClick: Event.handler \_ -> pure unit }
    [ text "content" ]

-- endregion

-- region svg
icon :: JSX
icon = S.svg { viewBox: "0 0 24 24", width: "24" }
  (S.path { d: "M4 12h16", stroke: "currentColor", strokeWidth: "2" } [])
-- endregion
