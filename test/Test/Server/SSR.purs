module Test.Server.SSR (spec) where

import Prelude

import Control.Promise (Promise, toAffE)
import DOM.HTML.Indexed.CrossOriginValue (CrossOriginValue(..))
import Data.Array as Array
import Data.ArrayBuffer.Types (Uint8Array)
import Data.Date (Month(..), canonicalDate)
import Data.DateTime (DateTime(..))
import Data.Enum (toEnum)
import Data.Maybe (Maybe(..), fromJust)
import Data.String (Pattern(..), contains, split)
import Data.Time (Time(..))
import Data.Tuple.Nested ((/\))
import Effect (Effect)
import Effect.Aff (Aff, Milliseconds(..), delay)
import Effect.Class (liftEffect)
import Effect.Exception (message)
import Effect.Exception.Unsafe (unsafeThrow)
import Effect.Ref as Ref
import Partial.Unsafe (unsafePartial)
import Solid.Async (createAsync, createAsyncWith, createAsyncWithInitial, serialized)
import Solid.Component (clientOnly, setup)
import Solid.Control as C
import Solid.DOM (unsafeTrustedHtml)
import Solid.DOM.HTML as H
import Solid.DOM.SVG as S
import Solid.JSX (JSX, reactive, text)
import Solid.Meta as Meta
import Solid.Store (createAsyncStoreWith, focus, value)
import Solid.Web.SSR as SSR
import Test.Solid (catches, logged, newLog, write)
import Test.Spec (Spec, describe, it)
import Test.Spec.Assertions (shouldEqual, shouldSatisfy)
import Web.Streams.ReadableStream (ReadableStream)

foreign import readAll :: ReadableStream Uint8Array -> Effect (Promise String)

html :: JSX -> Aff String
html view = _.html <$> liftEffect (SSR.renderToString { noScripts: true } (C.noHydration view))

has :: String -> String -> Boolean
has = contains <<< Pattern

count :: String -> String -> Int
count part whole = Array.length (split (Pattern part) whole) - 1

spec :: Spec Unit
spec = describe "server rendering" do
  catches "text or an attribute isn't escaped, or a javascript: URL is rendered" do
    page <- html $ H.a { title: "\"<b>", href: "javascript:alert(1)" } [ text "<script>", text "&" ]
    page `shouldEqual` """<a title="&quot;&lt;b>">&lt;script>&amp;</a>"""

  catches "an event handler, ref or false attribute is rendered" do
    page <- html $ H.button { onClick: \_ -> pure unit, ref: \_ -> pure unit, disabled: false, "aria-expanded": false, class: { on: true, off: false } } "x"
    page `shouldEqual` """<button aria-expanded="false" class="on">x</button>"""

  catches "an SVG element renders its attributes in lower case" do
    page <- html $ S.svg { viewBox: "0 0 1 1" } [ S.linearGradient { gradientUnits: "u" } [] ]
    page `shouldEqual` """<svg viewBox="0 0 1 1"><linearGradient gradientUnits="u"></linearGradient></svg>"""

  catches "the server runs a client-only load or component" do
    log <- newLog
    let
      loads = setup do
        value /\ _ <- createAsync $ pure $ write log "loaded" $> "secret"
        pure $ C.await (text "loading") value text
    page <- SSR.renderToStringAsync {} $ H.p {} [ loads, clientOnly (\(_ :: Unit) -> text "client") (text "fallback") unit ]
    logged [] log
    { loading: has "loading" page, fallback: has "fallback" page, leaked: has "secret" page || has ">client" page }
      `shouldEqual` { loading: true, fallback: true, leaked: false }

  catches "a serialized value is rendered but not sent, so the browser loads it again" do
    let
      view = setup do
        value /\ _ <- createAsyncWith { ssr: serialized } $ pure $ delay (Milliseconds 1.0) $> { user: Just "ada" }
        pure $ C.await (text "loading") value \user -> text (show <<< _.user <$> user)
    page <- SSR.renderToStringAsync {} $ H.p {} [ view ]
    count "ada" page `shouldEqual` 2

  catches "the stream ends before the async parts have arrived" do
    let
      view = setup do
        value /\ _ <- createAsyncWith { ssr: serialized } $ pure $ delay (Milliseconds 50.0) $> "late"
        pure $ C.await (text "loading") value text
    stream <- liftEffect $ SSR.renderToReadableStream {} $ H.p {} [ view ]
    page <- toAffE (readAll stream)
    page `shouldSatisfy` \text -> has "loading" text && has "late" text

  catches "an inline script is sent without the CSP nonce" do
    page <- SSR.renderToStringAsync { nonce: "n1" } $ setup do
      value /\ _ <- createAsyncWith { ssr: serialized } $ pure $ pure "x"
      pure $ C.await (text "") value text
    script <- liftEffect $ SSR.hydrationScript { nonce: "n1" }
    { page: count "<script" page - count """<script nonce="n1"""" page, script: count """nonce="n1"""" script }
      `shouldEqual` { page: 0, script: 1 }

  it "an error that errored handled is never reported" do
    log <- newLog
    page <- liftEffect $ SSR.renderToString { onError: write log <<< message } $ C.errored (\_ _ -> text "sorry") $
      reactive (pure unit <#> \_ -> unsafeThrow "boom")
    page.html `shouldSatisfy` has "sorry"
    logged [ "boom" ] log

  catches "head tags end up in the body, or an overridden one stays" do
    page <- liftEffect $ SSR.renderToString {} $ H.p {}
      [ Meta.meta { name: "description", content: "first" }
      , Meta.meta { name: "description", content: "second" }
      , Meta.meta { name: "description", content: "other", key: "k" }
      , Meta.style {} (unsafeTrustedHtml "a > b {}")
      ]
    { first: has "first" page.head, second: has "second" page.head, other: has "other" page.head, raw: has "a > b {}" page.head }
      `shouldEqual` { first: false, second: true, other: true, raw: true }
    page.html `shouldSatisfy` not has "description"

  catches "Open Graph meta, grouped Head tags, base, link preload, or externalScript are dropped" do
    page <- liftEffect $ SSR.renderToString {} $ H.div {}
      [ Meta.base { href: "https://purs-solid.dev/" }
      , Meta.head
          [ Meta.meta { property: "og:image", content: "https://purs-solid.dev/a.png" }
          , Meta.meta { property: "og:image", content: "https://purs-solid.dev/b.png" }
          ]
      , Meta.link { rel: "preload", as: "image", href: "/hero.webp", fetchPriority: "high" }
      , Meta.externalScript { src: "/app.js", defer: true, crossOrigin: Anonymous }
      ]
    { base: has """href="https://purs-solid.dev/"""" page.head
    , ogA: has """content="https://purs-solid.dev/a.png" property="og:image"""" page.head
    , ogB: has """content="https://purs-solid.dev/b.png" property="og:image"""" page.head
    , link: has """as="image"""" page.head && has """fetchpriority="high"""" page.head
    , script: has """src="/app.js"""" page.head && has """crossorigin="anonymous"""" page.head
    } `shouldEqual` { base: true, ogA: true, ogB: true, link: true, script: true }

  catches "renderToStringAsyncWithHead or streaming onHead drops head tags" do
    let
      view = setup do
        value /\ _ <- createAsyncWith { ssr: serialized } $ pure $ delay (Milliseconds 1.0) $> "Async Title"
        pure $ H.p {}
          [ Meta.meta { property: "og:site_name", content: "purs-solid" }
          , C.await (text "loading") value \t -> Meta.title t
          ]
    asyncPage <- SSR.renderToStringAsyncWithHead {} view
    has """property="og:site_name"""" asyncPage.head `shouldEqual` true
    has "Async Title" asyncPage.head `shouldEqual` true

    streamHead <- liftEffect $ Ref.new ""
    stream <- liftEffect $ SSR.renderToReadableStream { onHead: flip Ref.write streamHead } $
      H.p {} [ Meta.meta { property: "og:type", content: "website" } ]
    _ <- toAffE (readAll stream)
    captured <- liftEffect $ Ref.read streamHead
    has """property="og:type"""" captured `shouldEqual` true

  catches "Maybe attributes render Nothing in SSR" do
    page <- html $ H.div { title: Just "ok", id: Nothing, "aria-label": Nothing, "data-x": Just "1" } []
    page `shouldEqual` """<div data-x="1" title="ok"></div>"""

  catches "createAsyncStoreWith serialized doesn't render or serialize on the server" do
    let
      view = setup do
        loaded <- createAsyncStoreWith { ssr: serialized } $ pure $ delay (Milliseconds 1.0) $> { title: "from-server" }
        pure $ C.loading (text "loading") $ C.suspendStore loaded.store \store ->
          H.p {} (value (focus @"title" store))
    page <- SSR.renderToStringAsync {} view
    count "from-server" page `shouldEqual` 2

  catches "Meta nonce, hydrationScriptElement, negative-year DateTime, or createAsyncWithInitial SSR fail" do
    let
      ancient = unsafePartial $ DateTime
        (canonicalDate (fromJust (toEnum (-44))) March (fromJust (toEnum 15)))
        (Time (fromJust (toEnum 0)) (fromJust (toEnum 0)) (fromJust (toEnum 0)) (fromJust (toEnum 0)))
    page <- liftEffect $ SSR.renderToString {} $ H.div {}
      [ Meta.link { rel: "stylesheet", href: "/app.css", nonce: "n2" }
      , Meta.style { nonce: "n2" } (unsafeTrustedHtml "body{}")
      , Meta.script { nonce: "n2" } (unsafeTrustedHtml "window.__ok=1")
      , SSR.hydrationScriptElement { nonce: "n2" }
      , H.time { datetime: ancient } "ides"
      ]
    { linkNonce: has """<link """ page.head && has """href="/app.css"""" page.head && has """nonce="n2"""" page.head
    , styleNonce: has """<style nonce="n2"""" page.head && has ">body{}</style>" page.head
    , scriptNonce: has """<script nonce="n2"""" page.head && has ">window.__ok=1</script>" page.head
    , hydNonce: has """nonce="n2"""" page.html
    , timeAttr: has """datetime="-0044-03-15T00:00:00"""" page.html
    } `shouldEqual` { linkNonce: true, styleNonce: true, scriptNonce: true, hydNonce: true, timeAttr: true }

    initialPage <- SSR.renderToStringAsync {} $ setup do
      v /\ _ <- createAsyncWithInitial { ssr: serialized } "init" $ pure $ delay (Milliseconds 1.0) $> "resolved"
      pure $ H.p {} v
    has "init" initialPage `shouldEqual` true
    has "resolved" initialPage `shouldEqual` true

  it "configureServerErrors reports server errors and clears with Nothing" do
    log <- newLog
    liftEffect $ SSR.configureServerErrors (Just (write log <<< message))
    _ <- liftEffect $ SSR.renderToString {} $ C.errored (\_ _ -> text "fb1") $
      reactive (pure unit <#> \_ -> unsafeThrow "srv-err-1")
    logged [ "srv-err-1" ] log
    liftEffect $ SSR.configureServerErrors Nothing
    _ <- liftEffect $ SSR.renderToString {} $ C.errored (\_ _ -> text "fb2") $
      reactive (pure unit <#> \_ -> unsafeThrow "srv-err-2")
    logged [] log
