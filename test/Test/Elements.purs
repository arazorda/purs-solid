-- | Every kind of prop and child, for the browser suite to compare with and
-- | without compiled views.
module Test.Elements where

import Prelude

import DOM.HTML.Indexed.InputType (InputType(..))
import Data.Maybe (Maybe(..))
import Data.Tuple.Nested ((/\))
import Effect (Effect)
import Solid.Component (setup)
import Solid.Control as C
import Solid.DOM (unsafeTrustedHtml)
import Solid.DOM.HTML as H
import Solid.DOM.SVG as S
import Solid.JSX (JSX, text)
import Solid.Signal (createSignal, modify, set)
import Solid.Web (mount)
import Web.DOM.Element (setAttribute)
import Web.HTML.HTMLParagraphElement (toElement)

view :: JSX
view = setup do
  count /\ setCount <- createSignal 0
  let
    even = count <#> \n -> n `mod` 2 == 0
    shown = show <$> count
    maybeShown = even <#> if _ then Just "yes" else Nothing
    url = even <#> if _ then "/even" else "java\nscript:odd"
    shared = { class: "shared", title: shown }
  pure $ H.div { id: "all" }
    [ H.button { id: "add", onClick: \_ -> modify setCount (_ + 1) } "add"
    , H.p { class: "a b", title: "fixed", tabIndex: 1, "data-x": "1", "aria-hidden": true, role: "note" } "fixed"
    , H.p { class: shown, title: shown, tabIndex: count, "data-count": shown, "aria-hidden": even, "aria-label": shown, hidden: even } shown
    , H.p { title: maybeShown, "data-opt": maybeShown, "aria-label": maybeShown, role: Nothing, inert: even } "opt"
    , H.p { class: { even, always: true, never: false }, style: { color: "red", width: shown <#> (_ <> "px") } } []
    , H.p { style: "color: blue" } [ text "a", text shown, H.br {}, H.b {} shown ]
    , H.p { ref: \p -> setAttribute "data-ref" "ran" (toElement p) } "ref"
    , H.p { innerHTML: unsafeTrustedHtml "<i>raw</i>" } []
    , H.a { href: url } "link"
    , H.a { href: "javascript:alert(1)" } "blocked"
    , H.label { for: "text" } "label"
    , H.input { id: "text", type: InputText, value: shown, disabled: even, maxLength: 5, onInput: \_ -> set setCount 7 }
    , H.input { type: InputCheckbox, checked: even }
    , H.input { id: "uncontrolled", type: InputText, defaultValue: "init" }
    , H.input { id: "uncontrolled-check", type: InputCheckbox, defaultChecked: true }
    , H.select { id: "uncontrolled-select" } [ H.option { value: "a" } "a", H.option { value: "b", defaultSelected: true } "b" ]
    , H.p shared "shared"
    , H.ul {} [ C.forEachUnkeyed (count <#> \n -> [ show n, "last" ]) (H.li { class: shown }) ]
    , H.ul {} (map (H.li {}) [ "one", "two" ])
    , S.svg { viewBox: "0 0 1 1" }
        [ S.title {} "title"
        , S.a { href: "/svg" } [ S.circle { r: 1, opacity: 0.5, strokeWidth: count, class: shown } [] ]
        ]
    ]

main :: Effect Unit
main = mount view
