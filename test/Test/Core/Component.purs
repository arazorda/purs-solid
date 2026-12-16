module Test.Core.Component
  ( spec
  ) where

import Prelude

import Data.Array as Array
import Data.Either (either)
import Data.Maybe (Maybe(..))
import Data.String as String
import Data.Tuple.Nested ((/\))
import Effect (Effect)
import Effect.Aff (Milliseconds(..), delay)
import Effect.Class (liftEffect)
import Effect.Ref as Ref
import Solid.Codec as Codec
import Solid.Component as Component
import Solid.Component.JS (JsComponent, jsElement, Callback, Renderer, callback, renderer)
import Solid.DOM.HTML as H
import Solid.Event as Event
import Solid.JSX as JSX
import Solid.JSX (JSX)
import Solid.Scope as Scope
import Solid.Reactivity as R
import Solid.Signal (Accessor, createSignal, set)
import Solid.Unsafe (createRoot)
import Test.Core.Component.Chart as Chart
import Test.Core.Component.Greeting as Greeting
import Test.Solid (html, jsxValue, mount, mountFirstText, solidIt, waitForHtml)
import Test.Spec (Spec, describe)
import Test.Spec.Assertions (shouldEqual)
import Web.DOM.Element (Element)

greeting :: Component.Component { name :: String }
greeting = Component.component \props -> pure (JSX.text ("hello " <> props.name))

foreign import badge
  :: JsComponent
       ( label :: Accessor String
       , suffix :: Maybe String
       , onPick :: Callback String
       , renderItem :: Renderer Int
       , children :: Array JSX
       )

foreign import clickFirstSpan :: Element -> Effect Unit

spec :: Spec Unit
spec = describe "Solid.Component" do
  solidIt "scoped memos render and update through the public component API" do
    source /\ setter <- liftEffect (createSignal 2)
    seen <- liftEffect (Ref.new 0)
    let
      counter = Component.scoped \_ -> do
        twice <- R.createMemo ((_ * 2) <$> source)
        plusOne <- R.deriveMemo ((_ + 1) <$> twice)
        R.observeMemo plusOne (\n -> Scope.perform (Scope.writeRef n seen))
        pure (H.p { title: show <$> twice } (show <$> plusOne))
    mounted <- mount (Component.element counter {})
    html mounted >>= shouldEqual """<p title="4">5</p>"""
    liftEffect (set setter 3)
    html mounted >>= shouldEqual """<p title="6">7</p>"""
    liftEffect (Ref.read seen) >>= shouldEqual 7
    liftEffect mounted.dispose

  describe "JS components" do
    solidIt "props arrive as getters, callbacks, render callbacks and children" do
      picked <- liftEffect (Ref.new "")
      label /\ setLabel <- liftEffect (createSignal "ada")
      let
        use suffix = jsElement badge
          { label
          , suffix
          , onPick: callback Codec.string (Event.handler \result -> Event.perform (Scope.writeRef (either identity identity result) picked))
          , renderItem: renderer Codec.int (either JSX.text \n -> H.em {} [ JSX.text (show n) ])
          , children: [ JSX.text "a", H.u {} [ JSX.text "b" ] ]
          }
      mounted <- mount (H.div {} [ use Nothing, use (Just "?") ])
      html mounted >>= shouldEqual
        "<div><span>ada!</span><i><em>3</em></i><b>a<u>b</u></b><span>ada?</span><i><em>3</em></i><b>a<u>b</u></b></div>"
      liftEffect (set setLabel "grace")
      html mounted >>= shouldEqual
        "<div><span>grace!</span><i><em>5</em></i><b>a<u>b</u></b><span>grace?</span><i><em>5</em></i><b>a<u>b</u></b></div>"
      liftEffect (clickFirstSpan mounted.root)
      liftEffect (Ref.read picked) >>= shouldEqual "grace"
      liftEffect mounted.dispose

    solidIt "props can be left out" do
      label /\ _ <- liftEffect (createSignal "ada")
      mounted <- mount (jsElement badge { label, onPick: callback Codec.string (Event.handler \_ -> pure unit), renderItem: renderer Codec.int (const JSX.empty), children: [] })
      html mounted >>= shouldEqual "<span>ada!</span><i></i><b></b>"
      liftEffect mounted.dispose

  solidIt "element renders a component with its props" do
    rendered <- liftEffect do
      view <- createRoot \_ -> pure (Component.element greeting { name: "ada" })
      jsxValue view
    rendered `shouldEqual` "hello ada"

  solidIt "children resolves once and can be placed in the view" do
    let
      wrapper = Component.component \props -> do
        resolved <- Component.children (pure props.child)
        pure (H.section {} [ JSX.reactive resolved ])
    mounted <- mount (Component.element wrapper { child: JSX.text "child" })
    html mounted >>= shouldEqual "<section>child</section>"
    liftEffect mounted.dispose

  solidIt "lazy loads the definition on first use, under loading" do
    let lazyGreeting = Component.lazy Greeting.greeting
    { mounted, first } <- mountFirstText (Component.element lazyGreeting { name: "lin", fallback: JSX.text "loading" })
    first `shouldEqual` "loading"
    waitForHtml "hello lin" mounted
    liftEffect mounted.dispose

  solidIt "preload starts loading before first use" do
    let lazyGreeting = Component.lazy Greeting.greeting
    liftEffect (Component.preload lazyGreeting)
    let
      view = Component.element lazyGreeting { name: "lin", fallback: JSX.text "loading" }
      -- The import's timing isn't ours: remount until it has landed.
      afterPreload tries = do
        rendered <- mountFirstText view
        if rendered.first == "hello lin" || tries == 0 then pure rendered
        else liftEffect rendered.mounted.dispose *> delay (Milliseconds 5.0) *> afterPreload (tries - 1 :: Int)
    { mounted, first } <- afterPreload 400
    first `shouldEqual` "hello lin"
    liftEffect mounted.dispose

  solidIt "childrenArray lists the resolved children" do
    let
      counter = Component.component \props -> do
        list <- Component.childrenArray (pure props.child)
        pure (JSX.text (show <<< Array.length <$> list))
    mounted <- mount (Component.element counter { child: JSX.fragment [ JSX.text "a", JSX.text "b", JSX.text "c" ] })
    html mounted >>= shouldEqual "3"
    liftEffect mounted.dispose

  solidIt "createUniqueId returns distinct ids" do
    ids <- liftEffect $ createRoot \_ -> do
      a <- Component.createUniqueId
      b <- Component.createUniqueId
      pure { a, b }
    (ids.a /= ids.b && String.length ids.a > 0) `shouldEqual` true

  solidIt "clientOnly shows the fallback until the component has loaded" do
    chart <- liftEffect (Ref.new unit) <#> \_ -> Component.clientOnly Chart.chart
    { mounted, first } <- mountFirstText (Component.element chart { fallback: JSX.text "…", name: "lin" })
    first `shouldEqual` "…"
    waitForHtml "hello lin" mounted
    liftEffect mounted.dispose
