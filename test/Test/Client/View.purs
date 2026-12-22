module Test.Client.View (spec) where

import Prelude

import DOM.HTML.Indexed.InputType (InputType(..))
import DOM.HTML.Indexed.MenuType (MenuType(..))
import Data.Array as Array
import Data.Date (canonicalDate)
import Data.DateTime (DateTime(..))
import Data.Enum (toEnum)
import Data.Maybe (Maybe(..), fromJust)
import Data.Time (Time(..))
import Data.Traversable (traverse)
import Data.Tuple.Nested ((/\))
import Effect (Effect)
import Effect.Aff (Milliseconds(..), delay)
import Effect.Class (liftEffect)
import Effect.Exception (message)
import Effect.Exception.Unsafe (unsafeThrow)
import Effect.Uncurried (EffectFn1, mkEffectFn1)
import Partial.Unsafe (unsafePartial)
import Solid.Async (createAsync)
import Solid.Component (clientOnly, component, createUniqueId, lazy, setup)
import Solid.Component.JS (ExportedJsComponent, JsComponent, jsElement, toJsComponent)
import Solid.Control as C
import Solid.DOM (targetChecked, targetValue, unsafeTrustedHtml)
import Solid.DOM.HTML as H
import Solid.DOM.SVG as S
import Solid.JSX (JSX, reactive, text)
import Solid.JSX as JSX
import Solid.Meta as Meta
import Solid.Sanitize (sanitize)
import Solid.Setup (liftSetup, onCleanup)
import Solid.Signal (Accessor, createSignal, modify, set)
import Solid.Web (configureClientErrors, isDev, isHydrating, onHydrationEnd, renderWith)
import Test.Solid (catches, click, element, input, logged, mount, mountWith, newLog, shows, wait, write)
import Test.Spec (Spec, describe)
import Test.Spec.Assertions (shouldEqual)
import Web.DOM.Document as Web.DOM.Document
import Web.DOM.Element as Element
import Web.HTML (window)
import Web.HTML.HTMLDocument as HTMLDocument
import Web.HTML.HTMLInputElement as Input
import Web.HTML.HTMLParagraphElement as Paragraph
import Web.HTML.Window (document)

foreign import meter :: JsComponent (value :: Accessor Int, label :: String, onReset :: EffectFn1 Int Unit, children :: JSX)

foreign import panel :: JsComponent (value :: Accessor Int, onSave :: Int -> Effect Unit, onClose :: Effect Unit, children :: Array JSX)

foreign import invokeExported
  :: ExportedJsComponent (count :: Accessor Int, note :: Maybe String, onBump :: Int -> Effect Unit, onDone :: Effect Unit, children :: JSX)
  -> Accessor Int
  -> (Int -> Effect Unit)
  -> Effect Unit
  -> JSX
  -> JSX

spec :: Spec Unit
spec = describe "views" do
  catches "a reactive attribute, class, style or text stays at its first value" do
    on /\ setOn <- liftEffect $ createSignal false
    view <- mount $ H.div
      { id: show <$> on, hidden: on, class: { on }, style: { color: on <#> if _ then "red" else "blue" }, "data-on": show <$> on, "aria-expanded": on }
      [ text "is ", text (show <$> on) ]
    shows """<div aria-expanded="false" data-on="false" id="false" style="color: blue;">is false</div>""" view
    set setOn true
    shows """<div aria-expanded="true" data-on="true" id="true" style="color: red;" class="on" hidden="">is true</div>""" view
    liftEffect view.dispose

  catches "an input's value is set as an attribute, so typing detaches it" do
    value /\ setValue <- liftEffect $ createSignal "a"
    checked /\ setChecked <- liftEffect $ createSignal false
    log <- newLog
    view <- mount $ H.div {}
      [ H.input { id: "text", value, onInput: \event -> targetValue event >>= \typed -> write log typed *> set setValue typed }
      , H.input { id: "box", type: InputCheckbox, checked, onChange: \event -> targetChecked event >>= set setChecked }
      , text (show <$> checked)
      ]
    input "#text" "typed" view
    logged [ "typed" ] log
    set setValue "reset"
    target <- element "#text" view
    liftEffect (traverse Input.value (Input.fromElement target)) >>= shouldEqual (Just "reset")
    click "#box" view
    box <- element "#box" view
    liftEffect (traverse Input.checked (Input.fromElement box)) >>= shouldEqual (Just true)
    liftEffect view.dispose

  catches "a javascript: URL reaches the DOM" do
    view <- mount $ H.div {}
      [ H.a { href: " JavaScript:alert(1)" } "a"
      , H.a { href: (pure "java\nscript:alert(1)" :: Accessor String) } "b"
      , H.a { href: "/javascript:" } "c"
      ]
    shows """<div><a>a</a><a>b</a><a href="/javascript:">c</a></div>""" view
    liftEffect view.dispose

  catches "an SVG element that HTML also has gets the HTML namespace" do
    view <- mount $ S.svg { viewBox: "0 0 1 1" } [ S.a { href: "/x" } [ S.circle { strokeWidth: "2" } [] ] ]
    link <- element "a" view
    Element.namespaceURI link `shouldEqual` Just "http://www.w3.org/2000/svg"
    shows """<svg viewBox="0 0 1 1"><a xmlns="http://www.w3.org/2000/svg" href="/x"><circle stroke-width="2"></circle></a></svg>""" view
    liftEffect view.dispose

  catches "ref runs late or never, or innerHTML is escaped" do
    log <- newLog
    view <- mount $ H.p { ref: \p -> write log (Element.tagName (Paragraph.toElement p)), innerHTML: unsafeTrustedHtml "<b>x</b>" } []
    logged [ "P" ] log
    shows "<p><b>x</b></p>" view
    liftEffect view.dispose

  catches "a script in a user's HTML survives sanitize, or its formatting doesn't" do
    view <- mount $ H.p { innerHTML: sanitize """<b onclick="x()">b</b><script>x()</script><a href="javascript:x()">a</a><a href="https://x.dev">c</a>""" } []
    shows """<p><b>b</b><a>a</a><a href="https://x.dev" rel="noopener noreferrer">c</a></p>""" view
    liftEffect view.dispose

  catches "using a JSX value twice moves its DOM instead of copying it" do
    let item = H.i {} "x"
    view <- mount $ H.p {} [ item, item ]
    shows "<p><i>x</i><i>x</i></p>" view
    liftEffect view.dispose

  catches "a hidden branch is created anyway, or a closed one isn't cleaned up" do
    log <- newLog
    shown /\ setShown <- liftEffect $ createSignal false
    let content = setup $ liftSetup (write log "created") *> onCleanup (write log "closed") $> text "shown"
    view <- mount $ C.whenElse shown content (text "hidden")
    shows "hidden" view
    logged [] log
    set setShown true
    shows "shown" view
    set setShown false
    shows "hidden" view
    logged [ "created", "closed" ] log
    liftEffect view.dispose

  catches "showMaybe hides Just 0, or recreates its branch for every value" do
    log <- newLog
    value /\ setValue <- liftEffect $ createSignal (Just 0)
    view <- mount $ C.showMaybeElse value (\n -> setup $ liftSetup (write log "created") $> text (show <$> n)) (text "none")
    shows "0" view
    set setValue (Just 1)
    shows "1" view
    set setValue Nothing
    shows "none" view
    logged [ "created" ] log
    liftEffect view.dispose

  catches "caseOn recreates its branch when only the payload changes" do
    log <- newLog
    page /\ setPage <- liftEffect $ createSignal { tab: "a", n: 1 }
    view <- mount $ C.caseOn _.tab page \tab current -> setup do
      liftSetup $ write log tab
      pure $ text (current <#> \{ n } -> tab <> show n)
    set setPage { tab: "a", n: 2 }
    shows "a2" view
    set setPage { tab: "b", n: 3 }
    shows "b3" view
    logged [ "a", "b" ] log
    liftEffect view.dispose

  catches "a reordered list recreates its DOM" do
    items /\ setItems <- liftEffect $ createSignal [ "a", "b", "c" ]
    view <- mount $ H.ul {} [ C.forEach items \item -> H.li { id: item } item ]
    row <- element "#a" view
    liftEffect $ Element.setAttribute "class" "kept" row
    set setItems [ "c", "a" ]
    shows """<ul><li id="c">c</li><li id="a" class="kept">a</li></ul>""" view
    liftEffect view.dispose

  catches "forEachBy recreates a rebuilt row, or updates the rows that didn't change" do
    log <- newLog
    let a = { id: 1, name: "a" }
    rows /\ setRows <- liftEffect $ createSignal [ a, { id: 2, name: "b" } ]
    view <- mount $ C.forEachBy _.id rows \row -> setup do
      liftSetup $ write log "created"
      pure $ text $ row <#> \{ name } -> name
    set setRows [ { id: 2, name: "B" }, a ]
    shows "Ba" view
    logged [ "created", "created" ] log
    liftEffect view.dispose

  catches "forEachUnkeyed or repeat keeps rows past the end" do
    items /\ setItems <- liftEffect $ createSignal [ 1, 2, 3 ]
    count /\ setCount <- liftEffect $ createSignal 1
    view <- mount $ H.p {} [ C.forEachUnkeyed items (text <<< map show), text "|", C.repeat count (text <<< show) ]
    shows "<p>123|0</p>" view
    set setItems [ 7 ]
    set setCount 3
    shows "<p>7|012</p>" view
    liftEffect view.dispose

  catches "errored misses an error thrown by a later update, or can't recover" do
    log <- newLog
    n /\ setN <- liftEffect $ createSignal 1
    let
      risky = n <#> \value -> if value == 2 then unsafeThrow "two" else show value
      fallback err reset = H.button { onClick: \_ -> set setN 3 *> reset } (message <$> err)
    view <- mountWith (renderWith { onError: write log <<< message }) $ C.errored fallback $ H.p {} [ reactive (text <$> risky) ]
    set setN 2
    shows "<button>two</button>" view
    logged [ "two" ] log
    click "button" view
    shows "<p>3</p>" view
    liftEffect view.dispose

  catches "loadingOn keeps the old content when its key changes, or portal renders in place" do
    id /\ setId <- liftEffect $ createSignal 1
    view <- mount $ H.p {} $ C.loadingOn id (text "loading") $ setup do
      item /\ _ <- createAsync $ id <#> \n -> delay (Milliseconds 5.0) $> n
      pure $ JSX.fragment [ C.suspend item (text <<< map show), C.portal (H.i {} "elsewhere") ]
    wait 10.0
    shows "<p>1</p>" view
    set setId 2
    shows "<p>loading</p>" view
    wait 10.0
    shows "<p>2</p>" view
    liftEffect view.dispose

  catches "a JS component gets an accessor instead of its value, or loses a callback" do
    value /\ setValue <- liftEffect $ createSignal 1
    let props = { value, onReset: mkEffectFn1 (set setValue), children: H.i {} "child" }
    view <- mount $ jsElement meter props
    shows "<button>1 none <i>child</i></button>" view
    click "button" view
    shows "<button>0 none <i>child</i></button>" view
    liftEffect view.dispose

  catches "a lazy component breaks without the Vite plugin" do
    let greeting = component \{ name } -> pure $ H.b {} (name :: String)
    view <- mount $ C.loading (text "…") $ H.p {} [ lazy greeting { name: "a" }, clientOnly greeting (text "…") { name: "b" } ]
    shows "<p><b>a</b><b>b</b></p>" view
    liftEffect view.dispose

  catches "two components get the same unique id" do
    let field = setup $ createUniqueId <#> \id -> H.input { id }
    view <- mount $ H.p {} [ field, field ]
    ids <- traverse (\selector -> element selector view >>= liftEffect <<< Element.id) [ "input:first-child", "input:last-child" ]
    Array.length (Array.nub ids) `shouldEqual` 2
    liftEffect view.dispose

  catches "a reactive title doesn't reach the document" do
    title /\ setTitle <- liftEffect $ createSignal "one"
    view <- mount $ Meta.title title
    modify setTitle (_ <> "!")
    shows "" view
    liftEffect (window >>= document >>= HTMLDocument.title) >>= shouldEqual "one!"
    liftEffect view.dispose

  catches "optional attributes stay in the DOM when Nothing, or miss updates" do
    label /\ setLabel <- liftEffect $ createSignal (Nothing :: Maybe String)
    expanded /\ setExpanded <- liftEffect $ createSignal (Just false)
    view <- mount $ H.div
      { title: label
      , role: Nothing
      , "data-state": label
      , "aria-expanded": expanded
      }
      []
    shows """<div aria-expanded="false"></div>""" view
    set setLabel (Just "hi")
    set setExpanded Nothing
    shows """<div data-state="hi" title="hi"></div>""" view
    set setLabel Nothing
    shows "<div></div>" view
    liftEffect view.dispose

  catches "DateTime, MenuType, modern HTML attributes, or numeric SVG props fail to render" do
    let
      date = unsafePartial $ fromJust $ canonicalDate <$> toEnum 2026 <*> toEnum 12 <*> toEnum 22
      time = unsafePartial $ fromJust $ Time <$> toEnum 9 <*> toEnum 5 <*> toEnum 3 <*> toEnum 0
      dt = DateTime date time
    view <- mount $ H.div { popover: "auto", inert: false, enterKeyHint: "done" }
      [ H.time { datetime: dt } "today"
      , H.menu { type: MenuToolbar } []
      , H.img { src: "/a.png", loading: "lazy", decoding: "async", srcSet: "/a.png 1x, /b.png 2x", sizes: "100vw" }
      , H.slot { name: "header" } []
      , S.svg { width: 24, height: 24, viewBox: "0 0 24 24" }
          [ S.circle { cx: 12, cy: 12, r: 6, opacity: 0.5, strokeWidth: 2 } [] ]
      ]
    shows
      """<div enterkeyhint="done" popover="auto"><time datetime="2026-12-22T09:05:03">today</time><menu type="toolbar"></menu><img decoding="async" loading="lazy" sizes="100vw" src="/a.png" srcset="/a.png 1x, /b.png 2x"><slot name="header"></slot><svg height="24" viewBox="0 0 24 24" width="24"><circle cx="12" cy="12" opacity="0.5" r="6" stroke-width="2"></circle></svg></div>"""
      view
    liftEffect view.dispose

  catches "a javascript: URL in poster, cite, or srcset reaches the DOM" do
    view <- mount $ H.div {}
      [ H.video { poster: "javascript:alert(1)" } []
      , H.blockquote { cite: " JavaScript:alert(1)" } []
      , H.img { srcSet: "/ok.png 1x, javascript:alert(1) 2x" }
      ]
    shows "<div><video></video><blockquote></blockquote><img></div>" view
    liftEffect view.dispose

  catches "switch, indexed/fallback lists, repeatWith, or portalTo misbehave" do
    items /\ setItems <- liftEffect $ createSignal [ "a", "b" ]
    mode /\ setMode <- liftEffect $ createSignal 1
    maybeVal /\ setMaybeVal <- liftEffect $ createSignal (Nothing :: Maybe String)
    target <- liftEffect do
      doc <- window >>= document
      el <- HTMLDocument.toDocument doc # \d ->
        Web.DOM.Document.createElement "section" d
      pure el
    view <- mount $ H.div {}
      [ C.switchElse
          [ C.match ((_ == 1) <$> mode) (text "one")
          , C.matchMaybe maybeVal (\v -> text (append "m:" <$> v))
          ]
          (text "other")
      , H.ul {} [ C.forEachWithIndex items \item idx -> H.li {} (idx <#> \i -> show i <> ":" <> item) ]
      , H.ol {} [ C.forEachElse items (\item -> H.li {} item) (H.li {} "empty") ]
      , H.p {} [ C.repeatWith { from: 2, fallback: text "none" } (Array.length <$> items) (text <<< show) ]
      , C.portalTo target (H.b {} "portaled")
      ]
    shows "<div>one<ul><li>0:a</li><li>1:b</li></ul><ol><li>a</li><li>b</li></ol><p>23</p></div>" view
    shows "<b>portaled</b>" { root: target, dispose: pure unit }
    set setMode 2
    set setMaybeVal (Just "hi")
    set setItems []
    shows "<div>m:hi<ul></ul><ol><li>empty</li></ol><p>none</p></div>" view
    set setMaybeVal Nothing
    shows "<div>other<ul></ul><ol><li>empty</li></ol><p>none</p></div>" view
    liftEffect view.dispose

  catches "JsComponent plain values, Effect callbacks, Array JSX, or toJsComponent fail" do
    log <- newLog
    view <- mount $ jsElement panel
      { value: 5
      , onSave: \n -> write log ("save " <> show n)
      , onClose: write log "close"
      , children: [ H.span {} "a", H.b {} "b" ]
      }
    shows "<div><button>5</button><span>a</span><b>b</b></div>" view
    click "button" view
    logged [ "save 6", "close" ] log
    liftEffect view.dispose

    let
      wrapped = toJsComponent
        \{ count, note, onBump, onDone, children } ->
          H.div {}
            [ H.button { onClick: \_ -> onBump 9 *> onDone } (show <$> count)
            , H.span {} case note of
                Nothing -> "none"
                Just s -> s
            , children
            ]
    count /\ setCount <- liftEffect $ createSignal 3
    mounted <- mount $ invokeExported wrapped count (\n -> write log ("bump " <> show n)) (write log "done") (H.em {} "hi")
    shows "<div><button>3</button><span>none</span><em>hi</em></div>" mounted
    set setCount 7
    shows "<div><button>7</button><span>none</span><em>hi</em></div>" mounted
    click "button" mounted
    logged [ "bump 9", "done" ] log
    liftEffect mounted.dispose

  catches "defaultValue, defaultChecked, SVG click, forEach*WithIndexElse, or Web hooks fail" do
    log <- newLog
    items /\ setItems <- liftEffect $ createSignal [ { id: 1, name: "a" } ]
    view <- mount $ H.div {}
      [ H.input { id: "txt", defaultValue: "hello" }
      , H.input { id: "chk", type: InputCheckbox, defaultChecked: true }
      , S.svg { viewBox: "0 0 10 10" } [ S.circle { id: "dot", r: 4, onClick: \_ -> write log "svg-click" } [] ]
      , H.ul {} [ C.forEachByWithIndexElse _.id items (\row idx -> H.li {} ((\r i -> show i <> ":" <> r.name) <$> row <*> idx)) (H.li {} "empty") ]
      ]
    txt <- element "#txt" view
    chk <- element "#chk" view
    liftEffect (traverse Input.defaultValue (Input.fromElement txt)) >>= shouldEqual (Just "hello")
    liftEffect (traverse Input.defaultChecked (Input.fromElement chk)) >>= shouldEqual (Just true)
    click "#dot" view
    logged [ "svg-click" ] log
    set setItems []
    shows "<div><input value=\"hello\" id=\"txt\"><input checked=\"\" id=\"chk\" type=\"checkbox\"><svg viewBox=\"0 0 10 10\"><circle id=\"dot\" r=\"4\"></circle></svg><ul><li>empty</li></ul></div>" view
    liftEffect view.dispose

    liftEffect isDev >>= shouldEqual true
    liftEffect isHydrating >>= shouldEqual false
    liftEffect $ onHydrationEnd (write log "hyd-end")
    wait 5.0
    logged [ "hyd-end" ] log
    liftEffect $ configureClientErrors (Just (write log <<< message))
    liftEffect $ configureClientErrors Nothing
