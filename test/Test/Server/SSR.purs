module Test.Server.SSR (spec) where

import Prelude

import Control.Promise (Promise, toAffE)
import Data.Array as Array
import Data.ArrayBuffer.Types (Uint8Array)
import Data.Maybe (Maybe(..))
import Data.String (Pattern(..), contains, split)
import Data.Tuple.Nested ((/\))
import Effect (Effect)
import Effect.Aff (Aff, Milliseconds(..), delay)
import Effect.Class (liftEffect)
import Effect.Exception (message)
import Effect.Exception.Unsafe (unsafeThrow)
import Solid.Async (createAsync, createAsyncWith, serialized)
import Solid.Component (clientOnly, setup)
import Solid.Control as C
import Solid.DOM (unsafeTrustedHtml)
import Solid.DOM.HTML as H
import Solid.DOM.SVG as S
import Solid.JSX (JSX, reactive, text)
import Solid.Meta as Meta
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
