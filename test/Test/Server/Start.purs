module Test.Server.Start (spec) where

import Prelude

import Control.Promise (Promise, fromAff, toAffE)
import Data.Date (Month(..), canonicalDate)
import Data.DateTime (DateTime(..))
import Data.Either (isLeft)
import Data.Enum (toEnum)
import Data.Maybe (Maybe(..), fromJust, isNothing)
import Data.Nullable (Nullable, notNull, null)
import Data.Time (Time(..))
import Data.Tuple.Nested ((/\))
import Effect (Effect)
import Effect.Aff (Aff, Milliseconds(..), delay, try)
import Effect.Class (liftEffect)
import Effect.Exception (error, message)
import Effect.Uncurried (EffectFn2, runEffectFn2)
import Foreign.Object as Object
import Partial.Unsafe (unsafePartial)
import Solid.Component (setup)
import Solid.DOM.HTML as H
import Solid.JSX (JSX, text)
import Solid.Router.Query (query, queryKey)
import Solid.Sanitize (sanitize, sanitizeWith)
import Solid.Start.Middleware (MiddlewareFn, middleware)
import Solid.Start.RequestEvent (LocalKey, RenderMode(..), RequestEvent, appendResponseHeader, cookies, deleteCookie, getLocal, getNonce, getRequestEvent, localKey, setCookie, setLocal, setNonce, setRenderMode, setResponseHeader, setResponseStatus)
import Solid.Start.Response (Reply, httpHeader, httpHeaderAppend, httpStatus, httpStatusWith, markSafeError, redirect, redirectWith, reload, reloadWith, reply, replyWith)
import Solid.Start.ServerFunction (ServerFunction, Write, call, callReply, serverMutation)
import Solid.Start.ServerRenderSetup (ServerRenderSetupFn, serverRenderSetup)
import Solid.Web.SSR (renderToString)
import Test.Solid (catches, logged, newLog, write)
import Test.Spec (Spec, describe)
import Test.Spec.Assertions (shouldEqual)
import Web.Fetch.Request (Request)
import Web.Fetch.Response (Response)

type Outcome a = { result :: a, status :: Int, trace :: String, cookies :: Array String }

foreign import inRequestImpl :: forall a. EffectFn2 String (Effect (Promise a)) (Promise (Outcome a))
foreign import runMiddleware :: MiddlewareFn -> Effect (Promise String)
foreign import runServerRenderSetup :: ServerRenderSetupFn -> JSX -> Effect (Promise String)
foreign import rawResponseFn :: forall a. Int -> Nullable String -> ServerFunction Write Int (Reply a)
foreign import newRequest :: String -> Effect Request
foreign import setHeader :: String -> String -> Response -> Effect Unit
foreign import rawCall :: forall access a b. ServerFunction access a b -> String -> Effect (Promise String)
foreign import replyInfo :: forall a. Reply a -> { status :: Int, location :: String, revalidate :: String, custom :: String, value :: String }

inRequest :: forall a. String -> Aff a -> Aff (Outcome a)
inRequest cookie run = toAffE $ runEffectFn2 inRequestImpl cookie (fromAff run)

requestEvent :: Effect RequestEvent
requestEvent = unsafePartial fromJust <$> getRequestEvent

userKey :: LocalKey String
userKey = localKey "user"

otherKey :: LocalKey Int
otherKey = localKey "user"

spec :: Spec Unit
spec = describe "start mode" do
  catches "a malformed request reaches the function" do
    log <- newLog
    let rename = serverMutation \(input :: { id :: Int, name :: String }) -> write log (show input.id) $> { name: Just input.name }
    toAffE (rawCall rename """{"id":1,"name":"a"}""") >>= shouldEqual """{"name":"a"}"""
    bad <- toAffE (rawCall rename """{"id":"1","name":"a"}""")
    bad `shouldEqual` "error: An error occurred while decoding a JSON value:\n  At object key 'id':\n  Expected value of type 'Number'."
    logged [ "1" ] log

  catches "a server function called on the server changes its argument or result" do
    let echo = serverMutation \value -> pure { value, more: [ Just 1, Nothing ] }
    call echo { a: 1.5 } >>= shouldEqual { value: { a: 1.5 }, more: [ Just 1, Nothing ] }

  catches "HTML sanitized on the server isn't usable in the browser, or a missing field isn't Nothing" do
    let comment = serverMutation \(input :: { text :: String, by :: Maybe String }) -> pure { by: input.by, html: [ sanitize input.text ] }
    toAffE (rawCall comment """{"text":"<b onclick=1>a</b>"}""") >>= shouldEqual """{"html":["<b>a</b>"],"by":null}"""
    { html } <- call comment { text: "<b onclick=1>a</b>", by: Nothing }
    liftEffect (renderToString {} $ H.div {} $ html <#> \trusted -> H.p { innerHTML: trusted } []) <#> _.html >>= shouldEqual "<div _hk=1><p _hk=0><b>a</b></p></div>"

  catches "middleware can't rewrite the request or change the response" do
    let
      rewrite = middleware \_ _ next -> do
        response <- next =<< liftEffect (newRequest "https://app.test/new")
        liftEffect $ setHeader "x-trace" "seen" response
        pure response
    toAffE (runMiddleware rewrite) >>= shouldEqual "page /new seen"

  catches "a request sees another request's locals, or two keys with one name share a slot" do
    let
      user = do
        event <- liftEffect requestEvent
        { user: _, other: _ } <$> liftEffect (getLocal userKey event) <*> liftEffect (getLocal otherKey event)
    first <- inRequest "" $ liftEffect (requestEvent >>= setLocal userKey "ada") *> user
    second <- inRequest "" user
    [ first.result, second.result ] `shouldEqual` [ { user: Just "ada", other: Nothing }, { user: Nothing, other: Nothing } ]
    outside <- liftEffect getRequestEvent
    isNothing outside `shouldEqual` true

  catches "a cookie is sent without the safe defaults, or read without decoding" do
    { result, cookies: sent } <- inRequest "session=a%20b" $ liftEffect do
      event <- requestEvent
      setCookie {} "seen" "yes" event
      setCookie { maxAge: 0, httpOnly: false, sameSite: "strict" } "pref" "" event
      pure $ Object.lookup "session" (cookies event)
    result `shouldEqual` Just "a b"
    sent `shouldEqual` [ "seen=yes; Path=/; HttpOnly; Secure; SameSite=Lax", "pref=; Path=/; Max-Age=0; Secure; SameSite=Strict" ]

  catches "a status or header set in a handler or while rendering is lost" do
    handler <- inRequest "" $ liftEffect do
      event <- requestEvent
      setResponseStatus 201 event
      setResponseHeader "x-trace" "handler" event
    page <- inRequest "" $ liftEffect $ renderToString {} $ setup do
      httpStatus 404
      httpHeader "x-trace" "page"
      pure $ text "not found"
    [ handler.status, page.status ] `shouldEqual` [ 201, 404 ]
    [ handler.trace, page.trace ] `shouldEqual` [ "handler", "page" ]

  catches "a reply loses its value, status, target or the queries to reload" do
    let key = queryKey $ query "todos" \(_ :: Unit) -> pure 1
    replyInfo (redirect "/done" :: Reply Unit) `shouldEqual` { status: 302, location: "/done", revalidate: "", custom: "", value: "null" }
    replyInfo (redirectWith { status: 303, revalidate: [ key ] } "/done" :: Reply Unit) `shouldEqual`
      { status: 303, location: "/done", revalidate: "todos[", custom: "", value: "null" }
    replyInfo (reloadWith { revalidate: [ key ] } :: Reply Unit) `shouldEqual` { status: 200, location: "", revalidate: "todos[", custom: "", value: "null" }
    replyInfo (replyWith { status: 201, headers: Object.fromFoldable [ "x-custom" /\ "yes" ] } { id: Just 7 }) `shouldEqual`
      { status: 201, location: "", revalidate: "", custom: "yes", value: "{\"id\":7}" }

  catches "callReply mishandles Unit, Maybe Nothing, reload, redirect, or raw Response bodies" do
    let
      respondFn = serverMutation \(n :: Int) -> pure if n > 0 then reply { n } else redirect "/none"
      unitFn = serverMutation \(_ :: Unit) -> pure (reply unit)
      maybeFn = serverMutation \(flag :: Boolean) -> pure (reply (if flag then Just 3 else Nothing :: Maybe Int))
      reloadFn = serverMutation \(_ :: Unit) -> pure (reload :: Reply Int)
    callReply respondFn 4 >>= shouldEqual (Just { n: 4 })
    callReply respondFn 0 >>= shouldEqual Nothing
    callReply unitFn unit >>= shouldEqual (Just unit)
    callReply maybeFn false >>= shouldEqual (Just Nothing)
    callReply maybeFn true >>= shouldEqual (Just (Just 3))
    callReply reloadFn unit >>= shouldEqual Nothing
    callReply (rawResponseFn 200 (notNull """{"ok":true}""") :: ServerFunction Write Int (Reply { ok :: Boolean })) 1 >>= shouldEqual (Just { ok: true })
    callReply (rawResponseFn 302 null :: ServerFunction Write Int (Reply { ok :: Boolean })) 1 >>= shouldEqual Nothing

  catches "serverRenderSetup can't pass through or replace the app asynchronously" do
    let
      passthrough = serverRenderSetup \_ _ -> pure Nothing
      wrapApp = serverRenderSetup \_ app -> do
        delay (Milliseconds 1.0)
        pure $ Just (H.section {} [ app ])
    toAffE (runServerRenderSetup passthrough (H.p {} "from-app")) >>= shouldEqual "<p _hk=0>from-app</p>"
    toAffE (runServerRenderSetup wrapApp (H.p {} "from-app")) >>= shouldEqual "<section _hk=1><p _hk=0>from-app</p></section>"

  catches "deleteCookie, expires, header injection guard, nonce/renderMode, appendResponseHeader, or markSafeError fail" do
    let
      expiry = unsafePartial $ DateTime
        (canonicalDate (fromJust (toEnum 2030)) January (fromJust (toEnum 2)))
        (Time (fromJust (toEnum 3)) (fromJust (toEnum 4)) (fromJust (toEnum 5)) (fromJust (toEnum 0)))
    { result: nonceVal, cookies: sent } <- inRequest "" $ liftEffect do
      event <- requestEvent
      setCookie { expires: expiry } "exp" "1" event
      deleteCookie { partitioned: true } "sid" event
      appendResponseHeader "x-trace" "a" event
      appendResponseHeader "x-trace" "b" event
      setNonce "csp-1" event
      setRenderMode Async event
      getNonce event
    nonceVal `shouldEqual` Just "csp-1"
    sent `shouldEqual`
      [ "exp=1; Path=/; Expires=Wed, 02 Jan 2030 03:04:05 GMT; HttpOnly; Secure; SameSite=Lax"
      , "sid=; Path=/; Max-Age=0; HttpOnly; Secure; Partitioned; SameSite=Lax"
      ]

    badPath <- try $ inRequest "" $ liftEffect $ requestEvent >>= setCookie { path: "/ok\x00bad" } "a" "1"
    badDomain <- try $ inRequest "" $ liftEffect $ requestEvent >>= setCookie { domain: "a.test; Secure" } "a" "1"
    [ isLeft badPath, isLeft badDomain ] `shouldEqual` [ true, true ]

    page <- inRequest "" $ liftEffect $ renderToString {} $ setup do
      httpStatusWith 418 "I'm a teapot"
      httpHeaderAppend "x-trace" "first"
      httpHeaderAppend "x-trace" "second"
      pure $ text "tea"
    page.status `shouldEqual` 418
    page.trace `shouldEqual` "first, second"

    message (markSafeError (error "safe message")) `shouldEqual` "safe message"

  catches "sanitize or sanitizeWith allows unsafe tags, schemes, attributes, or leading-whitespace URLs" do
    let
      renderTrusted t = liftEffect (renderToString { noScripts: true } (H.div { innerHTML: t } [])) <#> _.html
    renderTrusted (sanitize """<a href="  https://user@evil.test">x</a><a href="  https://purs-solid.dev">ok</a>""") >>=
      shouldEqual """<div _hk=0><a>x</a><a href="https://purs-solid.dev" rel="noopener noreferrer">ok</a></div>"""

    let
      custom = sanitizeWith
        { allowedTags: [ "h2", "code", "a", "script", "iframe", "style", "object", "embed", "base", "meta", "link" ]
        , allowedAttributes: Object.fromFoldable [ "*" /\ [ "href", "target", "onclick", "*" ], "code" /\ [ "class" ] ]
        , allowedSchemes: [ "https", "javascript", "vbscript", "data" ]
        }
        """<h2>Title</h2><code class="lang-purs">x</code><script>bad()</script><iframe src="https://x"></iframe><style>body{}</style><a href="https://purs-solid.dev" onclick="alert(1)" onmouseover="alert(2)">ok</a><a href="javascript:alert(1)">js</a><a href="data:text/html,hi">data</a>"""
    renderTrusted custom >>=
      shouldEqual """<div _hk=0><h2>Title</h2><code class="lang-purs">x</code><a href="https://purs-solid.dev" rel="noopener noreferrer">ok</a><a>js</a><a>data</a></div>"""
