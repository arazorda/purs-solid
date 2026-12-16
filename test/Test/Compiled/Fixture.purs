-- | Every kind of element field, for comparing compiled templates with the
-- | runtime path (`test/compiled`).
module Test.Compiled.Fixture
  ( fixture
  , wrapper
  , main
  , hydrateMain
  , renderBody
  , renderScript
  ) where

import Prelude

import DOM.HTML.Indexed.ButtonType (ButtonType(..))
import DOM.HTML.Indexed.InputType (InputType(..))
import Data.Either (Either, either)
import Data.Tuple.Nested ((/\))
import Effect (Effect)
import Effect.Exception (Error, throwException)
import Solid.Component as Component
import Solid.Control as Control
import Data.Maybe as Maybe
import Solid.JSX as View
import Solid.DOM (customElement, html)
import Solid.DOM.Aria as Aria
import Solid.DOM.HTML as H
import Solid.DOM.SVG as S
import Solid.Event as Event
import Solid.JSX (JSX, text)
import Solid.Refined as Refined
import Solid.Sanitize (sanitize)
import Solid.Scope (setDataAttribute)
import Solid.Signal (Accessor, createBinding, createSignal, modify_)
import Solid.Web (hydrateAt, mountAt)
import Solid.Web.SSR as SSR
import Web.HTML.HTMLDivElement as HTMLDivElement
import Web.HTML.HTMLElement as HTMLElement

fixture :: Component.Component {}
fixture = Component.component \_ -> do
  count /\ setCount <- createSignal 0
  nameBinding <- createBinding "ada"
  doneBinding <- createBinding false
  items /\ _ <- createSignal [ "a", "b" ]
  let
    label = (\n -> "count " <> show n) <$> count
    odd = (\n -> n `mod` 2 == 1) <$> count
  pure $ H.main { id: "fixture", class: "shell", "data-kind": "fixture" }
    [ H.h1 { title: label, tabIndex: 2, hidden: false } [ text "Count: ", text (show <$> count) ]
    , H.button { id: "inc", type: ButtonButton, onClick: Event.handler \_ -> modify_ setCount (_ + 1) } "+1"
    , H.button { disabled: odd } "disabled when odd"
    , H.p { class: { odd, even: not <$> odd, static: true } } label
    , H.p { class: label } "class from an accessor"
    , H.p { style: "padding: 1px" } "style text"
    , H.p { style: { color: (\o -> if o then "red" else "blue") <$> odd, margin: "0" } } "style record"
    , H.section { ref: \section -> setDataAttribute "ref" "yes" (HTMLElement.toElement section) } []
    , H.input { id: "name", type: InputText, bindValue: nameBinding, placeholder: "name" }
    , H.input { id: "done", type: InputCheckbox, bindChecked: doneBinding }
    , H.a { id: "link", href: Refined.urlOrHash "/docs" } "docs"
    , H.table {} [ H.tbody {} [ H.tr {} [ H.td {} "cell" ] ] ]
    , H.div {} (html (sanitize "<b onclick='bad()'>bold</b>"))
    , H.p {} label
    , H.div
        { role: "status"
        , "aria-live": Aria.Polite
        , "aria-hidden": odd
        , "aria-level": 2
        , "aria-valuenow": 0.5
        , "aria-relevant": Aria.AdditionsText
        , "on:rowReady": Event.handler \_ -> modify_ setCount (_ + 10)
        , ref: \el -> setDataAttribute "ref" "yes" (HTMLDivElement.toElement el)
        }
        "aria"
    , S.svg { viewBox: "0 0 10 10", width: "10" } (S.circle { cx: "5", cy: "5", r: "4", fill: label } [])
    , H.br {}
    , Maybe.fromMaybe View.empty $ customElement "x-widget" { "data-label": "hi", "data-count": "2" } [ text "custom" ]
    , H.ul {} (Control.forEach items \item -> pure (H.li { "data-item": item } item))
    , H.p {} [ text "a", H.b {} "b", text label, H.i {} [], text "c" ]
    , H.p {} (H.span {} "single child")
    , Control.when odd (H.em {} "odd")
    , wrapper { id: "runtime-wrapper", title: label }
    , withFirst [ H.span {} "second ", H.span {} "third" ]
    ]

-- | purs-backend-es writes `[ … ] <> children` as `[ …, ...children ]`.
withFirst :: Array JSX -> JSX
withFirst children = H.p { id: "spread" } ([ H.span {} "first " ] <> children)

-- | Props that arrive as a parameter keep their element on the runtime path.
wrapper :: { id :: String, title :: Accessor String } -> JSX
wrapper props = H.div props [ H.span { class: "inner" } "compiled inside a runtime element" ]

main :: Effect Unit
main = mountAt "app" (Component.element fixture {})

hydrateMain :: Effect Unit
hydrateMain = hydrateAt "app" (Component.element fixture {})

renderBody :: Effect String
renderBody = SSR.renderToString (Component.element fixture {}) >>= orThrow

renderScript :: Effect String
renderScript = SSR.hydrationScript >>= orThrow

orThrow :: forall a. Either Error a -> Effect a
orThrow = either throwException pure
