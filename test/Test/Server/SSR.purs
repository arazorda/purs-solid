module Test.Server.SSR
  ( spec
  ) where

import Prelude

import Control.Promise (Promise, toAffE)
import Data.ArrayBuffer.Types (Uint8Array)
import Data.Either (Either(..), either)
import Data.Generic.Rep (class Generic)
import Data.String (Pattern(..), contains)
import Data.Tuple.Nested ((/\))
import Effect (Effect)
import Effect.Aff (Aff, Milliseconds(..), throwError)
import Effect.Class (liftEffect)
import Effect.Exception (Error, message)
import Effect.Ref as Ref
import Partial.Unsafe (unsafeCrashWith)
import Solid.Application as Application
import Solid.Async (Load, delay, createAsync, createAsyncWith, serialized, withCodec)
import Solid.Codec as Codec
import Solid.Component as Component
import Solid.Control as Control
import Solid.DOM.HTML as H
import Solid.DOM.SVG as S
import Solid.Event as Event
import Solid.JSX (JSX, text)
import Solid.Scope as Scope
import Solid.Signal (createSignal)
import Solid.Unsafe (trustHtml)
import Solid.Web.SSR as SSR
import Test.Core.Component.Chart as Chart
import Test.Solid (expectDiagnostic, solidIt)
import Test.Spec (Spec, describe)
import Test.Spec.Assertions (shouldEqual, shouldSatisfy)
import Web.Streams.ReadableStream (ReadableStream)

render :: JSX -> Aff String
render view = liftEffect (SSR.renderToString view) >>= orFail

renderAsync :: JSX -> Aff String
renderAsync view = SSR.renderToStringAsync view >>= orFail

orFail :: forall a. Either Error a -> Aff a
orFail = either throwError pure

has :: String -> String -> Boolean
has fragment = contains (Pattern fragment)

foreign import readAllImpl :: ReadableStream Uint8Array -> Effect (Promise String)

readAll :: ReadableStream Uint8Array -> Aff String
readAll = toAffE <<< readAllImpl

later :: forall a. a -> Load a
later value = delay (Milliseconds 10.0) $> value

data Status = Online | Offline String

renderStatus :: Status -> String
renderStatus = case _ of
  Online -> "online"
  Offline reason -> "offline: " <> reason

derive instance Generic Status _

statusCodec :: Codec.Codec Status
statusCodec = Codec.generic (Codec.sum Codec.nullary (Codec.constructor Codec.string))

spec :: Spec Unit
spec = describe "Solid.Web.SSR" do
  solidIt "a shared application renders the decoded props with a named schema" do
    let
      app = Application.application @"hello" @"v1" "build-A" {} (Codec.record { name: Codec.string })
        (Application.component \props -> pure (H.p {} props.name))
    result <- Application.render app { name: "Ada" }
    case result of
      Left err -> throwError err
      Right page -> do
        shouldSatisfy page.html (has "Ada")
        shouldEqual (_.props <$> Application.inspect app page.props) (Right { name: "Ada" })
        let
          other = Application.application @"hello" @"v1" "build-B" {} (Codec.record { name: Codec.string })
            (Application.component \props -> pure (H.p {} props.name))
        shouldEqual (_.props <$> Application.inspect other page.props) (Left "Application build mismatch")

  solidIt "renders elements, attributes and escaped text with hydration keys" do
    html <- render $ H.div { id: "root", class: "box" } (H.span {} "<b>&</b>")
    html `shouldSatisfy` has """id="root""""
    html `shouldSatisfy` has """class="box""""
    html `shouldSatisfy` has "&lt;b>&amp;&lt;/b>"
    html `shouldSatisfy` has "_hk="

  solidIt "reactive props and text render their current value; events and refs are omitted" do
    html <- render $ Component.element
      ( Component.component \_ -> do
          label /\ _ <- createSignal "now"
          active /\ _ <- createSignal true
          pure $ H.button
            { title: label, class: { btn: true, active }, onClick: Event.handler \_ -> pure unit, ref: \_ -> pure unit }
            label
      )
      {}
    html `shouldSatisfy` has """title="now""""
    html `shouldSatisfy` has "active btn"
    html `shouldSatisfy` has ">now<"
    html `shouldSatisfy` (not <<< has "onclick")

  solidIt "renders SVG elements" do
    html <- render $ S.svg { viewBox: "0 0 1 1" } (S.circle { r: "1" } [])
    html `shouldSatisfy` has """viewBox="0 0 1 1""""
    html `shouldSatisfy` has "<circle"

  describe "async values" do
    let
      page ssrOptions = Component.element
        ( Component.component \_ -> do
            greeting /\ _ <- createAsyncWith ssrOptions (pure (later "hello from the server"))
            pure (Control.await (text "loading…") greeting (H.p {}))
        )
        {}
      withLoading view = Control.loading (text "loading…") view

    solidIt "load on the client by default: the server renders the fallback" do
      html <- renderAsync $ withLoading $ Component.element
        ( Component.component \_ -> do
            greeting /\ _ <- createAsync (pure (later "never on the server"))
            pure (Control.await (text "loading…") greeting text)
        )
        {}
      html `shouldSatisfy` has "loading…"
      html `shouldSatisfy` (not <<< has "never on the server")

    solidIt "serialized values load on the server and are sent with the page" do
      html <- renderAsync $ withLoading $ page { ssr: serialized }
      html `shouldSatisfy` has "<p"
      html `shouldSatisfy` has "hello from the server"

    solidIt "renderToString renders fallbacks without waiting" do
      html <- render $ withLoading $ page { ssr: serialized }
      html `shouldSatisfy` has "loading…"

    solidIt "ADTs load on the server through a codec" do
      html <- renderAsync $ withLoading $ Component.element
        ( Component.component \_ -> do
            status /\ _ <- createAsyncWith { ssr: withCodec statusCodec }
              (pure (later (Offline "maintenance")))
            pure (Control.await (text "loading…") status (text <<< map renderStatus))
        )
        {}
      html `shouldSatisfy` has "offline: maintenance"

    solidIt "renderToReadableStream streams the settled HTML" do
      stream <- liftEffect (SSR.renderToReadableStream {} (withLoading (page { ssr: serialized }))) >>= orFail
      html <- readAll stream
      html `shouldSatisfy` has "hello from the server"

  solidIt "hydration script honours the nonce, and noScripts omits scripts" do
    script <- liftEffect (SSR.hydrationScriptWith { nonce: "abc123" }) >>= orFail
    script `shouldSatisfy` has "abc123"
    html <- liftEffect (SSR.renderToStringWith { noScripts: true } (H.p {} "static")) >>= orFail
    (has "<script" html) `shouldEqual` false

  solidIt "onError sees errors the render handles" do
    seen <- liftEffect (Ref.new [])
    let broken = Component.component \_ -> unsafeCrashWith "boom"
    expectDiagnostic "SSR_RENDER_ERROR_CONTAINED" do
      html <-
        liftEffect
          ( SSR.renderToStringWith { onError: \e -> Scope.modifyRef (_ <> [ message e ]) seen }
              (Control.errored (\_ _ -> pure (text "fallback")) (Component.element broken {}))
          ) >>= orFail
      html `shouldSatisfy` has "fallback"
    liftEffect (Ref.read seen) >>= shouldEqual [ "boom" ]

  solidIt "clientOnly components render only their fallback on the server" do
    let chart = Component.clientOnly Chart.chart
    html <- render (H.div {} (Component.element chart { fallback: text "chart soon", name: "lin" }))
    html `shouldSatisfy` has "chart soon"

  solidIt "streamed renders can write after the shell and at the end" do
    html <-
      SSR.renderToStringAsyncWith
        { onCompleteShell: \write -> write (trustHtml "<!--shell-->"), onCompleteAll: \write -> write (trustHtml "<!--all-->") }
        (H.p {} "body") >>= orFail
    html `shouldSatisfy` has "<!--shell-->"
    html `shouldSatisfy` has "<!--all-->"

  solidIt "the hydration script captures the given events" do
    script <- liftEffect (SSR.hydrationScriptWith { eventNames: [ "pointerdown" ] }) >>= orFail
    script `shouldSatisfy` has "pointerdown"
