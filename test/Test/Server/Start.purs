module Test.Server.Start (spec) where

import Prelude

import Control.Promise (Promise, fromAff, toAffE)
import Data.Maybe (Maybe(..), fromJust, isNothing)
import Effect (Effect)
import Effect.Aff (Aff)
import Effect.Class (liftEffect)
import Effect.Uncurried (EffectFn2, runEffectFn2)
import Foreign.Object as Object
import Partial.Unsafe (unsafePartial)
import Solid.Component (setup)
import Solid.DOM.HTML as H
import Solid.JSX (text)
import Solid.Router.Query (query, queryKey)
import Solid.Sanitize (sanitize)
import Solid.Start.Middleware (MiddlewareFn, middleware)
import Solid.Start.RequestEvent (RequestEvent, LocalKey, cookies, getLocal, getRequestEvent, localKey, setCookie, setLocal, setResponseHeader, setResponseStatus)
import Solid.Start.Response (Reply, httpHeader, httpStatus, redirect, redirectWith, reloadWith, replyWith)
import Solid.Start.ServerFunction (ServerFunction, call, serverMutation)
import Solid.Web.SSR (renderToString)
import Test.Solid (catches, logged, newLog, write)
import Test.Spec (Spec, describe)
import Test.Spec.Assertions (shouldEqual)
import Web.Fetch.Request (Request)
import Web.Fetch.Response (Response)

type Outcome a = { result :: a, status :: Int, trace :: String, cookies :: Array String }

foreign import inRequestImpl :: forall a. EffectFn2 String (Effect (Promise a)) (Promise (Outcome a))
foreign import runMiddleware :: MiddlewareFn -> Effect (Promise String)
foreign import newRequest :: String -> Effect Request
foreign import setHeader :: String -> String -> Response -> Effect Unit
foreign import rawCall :: forall access a b. ServerFunction access a b -> String -> Effect (Promise String)
foreign import replyInfo :: forall a. Reply a -> { status :: Int, location :: String, revalidate :: String, value :: String }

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
    replyInfo (redirect "/done" :: Reply Unit) `shouldEqual` { status: 302, location: "/done", revalidate: "", value: "null" }
    replyInfo (redirectWith { status: 303, revalidate: [ key ] } "/done" :: Reply Unit) `shouldEqual`
      { status: 303, location: "/done", revalidate: "todos[", value: "null" }
    replyInfo (reloadWith { revalidate: [ key ] } :: Reply Unit) `shouldEqual` { status: 200, location: "", revalidate: "todos[", value: "null" }
    replyInfo (replyWith { status: 201 } { id: Just 7 }) `shouldEqual` { status: 201, location: "", revalidate: "", value: "{\"id\":7}" }
