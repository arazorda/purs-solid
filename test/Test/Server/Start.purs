module Test.Server.Start
  ( spec
  ) where

import Prelude
import Solid.Setup as Setup

import Control.Promise (Promise, toAffE)
import Data.Argonaut.Core (Json, fromString, fromNumber)
import Data.Argonaut.Parser (jsonParser)
import Data.Array (range)
import Data.Foldable (for_)
import Data.Generic.Rep (class Generic)
import Data.Int as Int
import Data.Either (Either(..), isLeft)
import Data.Maybe (Maybe(..), fromMaybe, isNothing, maybe)
import Data.Nullable (Nullable, notNull, null)
import Effect (Effect)
import Effect.Aff as Aff
import Effect.Aff (Aff)
import Effect.Class (liftEffect)
import Effect.Ref as Ref
import Foreign.Object (Object)
import Solid.Reactivity (withFlush)
import Solid.Start.Mutation as Mutation
import Solid.Start.Read as Read
import Solid.Revision as Revision
import Control.Parallel (parSequence)
import Effect.Exception (throw)
import Effect.Exception as Exception
import Solid.Codec as Codec
import Solid.Component as Component
import Solid.Internal.ServerFunction (Endpoint)
import Solid.JSX (text)
import Solid.Refined as Refined
import Solid.Router.Query as Query
import Solid.Start.Middleware (MiddlewareFn, middleware)
import Solid.Start.RequestEvent as Request
import Solid.Start.Response (Reply, httpHeader, httpStatus, redirectWith, reloadWith, reply, respondWith)
import Solid.Start.ServerFunction (class Serializable, serverReply, ServerReply, ServerQuery, call, serverQuery, serverQueryWithEvent)
import Solid.Web.SSR as SSR
import Test.Solid (solidIt)
import Test.Spec (Spec, describe)
import Test.Spec.Assertions (shouldEqual)
import Web.Fetch.Request (Request)
import Web.Fetch.Response (Response)

echo :: ServerQuery { name :: String, tag :: Maybe String } { greeting :: String }
echo = serverQuery \{ name, tag } ->
  pure { greeting: "hello " <> name <> maybe "" (\t -> " (" <> t <> ")") tag }

data MultiArg = Empty | Pair Int String

derive instance Generic MultiArg _
derive instance Eq MultiArg
instance Show MultiArg where
  show Empty = "Empty"
  show (Pair a b) = "Pair " <> show a <> " " <> show b

newtype UserId = UserId String

derive newtype instance Serializable UserId
derive newtype instance Eq UserId
derive newtype instance Show UserId

echoId :: ServerQuery UserId UserId
echoId = serverQuery pure

session :: ServerQuery String (Maybe String)
session = serverQueryWithEvent \event name -> pure (Request.cookie name event)

foreign import queryName :: Query.QueryKey -> String
foreign import newRequest :: String -> String -> Effect Request
foreign import textResponse :: String -> Effect Response
foreign import responseHeader :: String -> Response -> Effect String
foreign import runMiddleware :: MiddlewareFn -> Request -> Effect (Promise Response)

foreign import withRequestEventImpl
  :: forall a. Request -> Effect a -> Effect { result :: a, status :: Int, headers :: Array String, trace :: String }

foreign import responseText :: Response -> Effect (Promise String)

foreign import replyInfo
  :: forall a. Reply a -> { status :: Int, location :: String, revalidate :: String, value :: Nullable a }

foreign import roundTrip :: Json -> Json
foreign import rawCall :: forall mode a b. Endpoint mode a b -> Json -> Effect (Promise Json)
foreign import runMutation :: ServerReply Int Int -> Effect (Promise (Reply Int))
foreign import invalidResult :: ServerQuery Int Int

spec :: Spec Unit
spec = describe "Solid.Start" do
  solidIt "round trips nested absences and finite values through JSON" do
    let schema = Codec.derived :: Codec.Codec { price :: Refined.FiniteNumber, note :: Maybe (Maybe Unit) }
    for_ (range (-100) 100) \n -> do
      let value = Refined.finiteNumber (Int.toNumber n / 3.0)
      for_ [ Nothing, Just Nothing, Just (Just unit) ] \note -> do
        let input = { price: _, note } <$> value
        shouldEqual (input >>= Codec.decode schema <<< roundTrip <<< Codec.encode schema) input
    for_ [ 0.0 / 0.0, 1.0 / 0.0, -1.0 / 0.0 ] \n -> do
      shouldEqual (isLeft (Refined.finiteNumber n)) true
      shouldEqual (isLeft (Codec.decode Refined.finiteNumberCodec (fromNumber n))) true
    let bad = Codec.encode (Codec.array (Codec.record { id: Codec.string })) [ { id: "bad" } ]
    shouldEqual (Codec.decodeDetailed (Codec.array (Codec.record { id: Codec.int })) bad)
      (Left { path: [ Codec.Index 0, Codec.Field "id" ], message: "expected 32-bit integer" })

  solidIt "keeps the matching sum constructor's payload path" do
    let
      wrong = Codec.encode (Codec.either Codec.string Codec.string)
      decode = Codec.decodeDetailed (Codec.either Codec.int Codec.int)
    for_ [ Left "bad", Right "bad" ] \side ->
      shouldEqual (decode (wrong side)) (Left { path: [ Codec.Field "value" ], message: "expected 32-bit integer" })

  solidIt "rejects malformed requests before running a server function and invalid responses before returning" do
    bad <- Aff.try (toAffE (rawCall echo (fromString "not a record")))
    shouldEqual (isLeft bad) true
    invalid <- Aff.try (call invalidResult 5)
    shouldEqual (isLeft invalid) true
    let mutation = serverReply (\(n :: Int) -> pure (respondWith { status: 202 } (n + 1)))
    response <- toAffE (runMutation mutation)
    shouldEqual (replyInfo response) { status: 202, location: "", revalidate: "", value: notNull 8 }
    rejected <- Aff.try (toAffE (rawCall mutation (fromString "bad")))
    shouldEqual (isLeft rejected) true
    let checked = serverQuery pure :: ServerQuery Refined.PositiveInt Refined.PositiveInt
    zero <- Aff.try (toAffE (rawCall checked (Codec.encode Codec.int 0)))
    shouldEqual (isLeft zero) true

  solidIt "binds the ID and revision to the read and reports a stale write as a conflict" do
    let
      loadUser :: ServerQuery Refined.UserId (Revision.Snapshot Refined.UserEntity { name :: String })
      loadUser = serverQuery \id -> Read.snapshot id 4 { name: "Ada" }
    userId <- case Refined.userId 7 of
      Left msg -> Aff.throwError (Aff.error msg)
      Right key -> pure key
    original <- call loadUser userId
    shouldEqual (Revision.value original) { name: "Ada" }
    let
      next = serverQuery \id -> Read.snapshot id 5 { name: "Grace" }
    latest <- call next (Revision.identityOf original)
    state <- liftEffect (Ref.new original)
    let
      rename = Mutation.versioned \target expected (change :: { name :: String }) ->
        liftEffect $ Ref.modify'
          ( \current ->
              if target == Revision.identityOf current && expected == Revision.revision current then
                { state: latest, value: Right change.name }
              else { state: current, value: Left { currentRevision: Revision.revision current } }
          )
          state
    for_ [ { id: 7, expectedRevision: -1 }, { id: 0, expectedRevision: 4 } ] \bad -> do
      rejected <- Aff.try
        ( toAffE
            ( rawCall rename
                ( Codec.encode Codec.derived
                    { id: bad.id, expectedRevision: bad.expectedRevision, change: { name: "bad" } }
                )
            )
        )
      shouldEqual (isLeft rejected) true
    missing <- Aff.try (toAffE (rawCall rename (Codec.encode Codec.derived { id: 7, change: { name: "missing" } })))
    shouldEqual (isLeft missing) true
    call rename (Mutation.edit original { name: "Grace" }) >>= flip shouldEqual (Right "Grace")
    call rename (Mutation.edit original { name: "stale" }) >>= flip shouldEqual (Left { currentRevision: Revision.revision latest })
    liftEffect (Revision.value <$> Ref.read state) >>= flip shouldEqual { name: "Grace" }

  solidIt "deduplicates concurrent writes per principal and rejects changed retry input" do
    count <- liftEffect (Ref.new 0)
    principal <- liftEffect (Ref.new "one")
    let
      save :: Mutation.Retryable Int Int
      save = Mutation.idempotent (liftEffect (Ref.read principal)) \_ _ -> do
        Aff.delay (Aff.Milliseconds 2.0)
        liftEffect (Ref.modify (_ + 1) count)
      attempt input = toAffE (rawCall save (Codec.encode Codec.derived { key: "de113bc1-1eaf-42ea-b60e-423ce7bacb3f", input }))
    _ <- parSequence [ attempt 1, attempt 1 ]
    _ <- attempt 1
    liftEffect (Ref.read count) >>= shouldEqual 1
    Aff.try (attempt 2) >>= isLeft >>> shouldEqual true
    liftEffect (Ref.write "two" principal)
    _ <- attempt 1
    liftEffect (Ref.read count) >>= shouldEqual 2

  solidIt "server functions called on the server run directly" do
    result <- call echo { name: "ada", tag: Just "x" }
    result `shouldEqual` { greeting: "hello ada (x)" }
    result' <- call echo { name: "bob", tag: Nothing }
    result' `shouldEqual` { greeting: "hello bob" }
    call echoId (UserId "7") >>= shouldEqual (UserId "7")

  solidIt "middleware wraps the rest of the chain" do
    request <- liftEffect (newRequest "https://app.test/" "")
    let
      addHeader = middleware \_ forwarded next -> do
        response <- next forwarded
        liftEffect (setHeader "x-app" "purs-solid" response)
        pure response
    response <- toAffE (runMiddleware addHeader request)
    liftEffect (responseHeader "x-app" response) >>= shouldEqual "purs-solid"

  solidIt "middleware can pass a rewritten request on" do
    request <- liftEffect (newRequest "https://app.test/old" "")
    let
      rewrite = middleware \_ _ next -> do
        moved <- liftEffect (newRequest "https://app.test/new" "")
        next moved
    response <- toAffE (runMiddleware rewrite request)
    toAffE (responseText response) >>= shouldEqual "ok https://app.test/new"

  solidIt "middleware and server functions get the request event" do
    request <- liftEffect (newRequest "https://app.test/" "session=abc")
    let
      check = middleware \event _ next -> do
        found <- call session "session"
        let seen = fromMaybe "" found <> "-" <> fromMaybe "" (Request.cookie "session" event)
        next =<< liftEffect (newRequest ("https://app.test/" <> seen) "")
    response <- toAffE (runMiddleware check request)
    toAffE (responseText response) >>= shouldEqual "ok https://app.test/abc-abc"

  solidIt "server functions and middleware set the response status and headers" do
    request <- liftEffect (newRequest "https://app.test/" "")
    scoped <- liftEffect $ withRequestEventImpl request do
      event <- Request.getRequestEvent >>= maybe' (throw "no request event")
      Request.setResponseStatus 201 event
      Request.setResponseHeader "x-trace" "a" event
      Request.appendResponseHeader "x-trace" "b" event
      Request.deleteCookie "session" {} event
    scoped.status `shouldEqual` 201
    scoped.trace `shouldEqual` "a, b"
    scoped.headers `shouldEqual` [ "session=; Path=/; Max-Age=0; Expires=Thu, 01 Jan 1970 00:00:00 GMT; Secure" ]

  solidIt "unbundled server functions have independent query identities" do
    let key = Query.queryKey (Query.queryServer echo)
    shouldEqual (key == Query.queryKey (Query.queryServer echo)) true
    shouldEqual (key == Query.queryKey (Query.queryServer session)) false

  solidIt "replies carry redirects, reloads and values" do
    replyInfo (redirectWith { status: 303 } (Refined.urlOrHash "/done") :: Reply Int) `shouldEqual` { status: 303, location: "/done", revalidate: "", value: null }
    todos <- liftEffect (Query.query "todos" (\(_ :: Unit) -> pure [ "a" ]))
    other <- liftEffect (Query.query "todos" (\(_ :: Unit) -> pure 7))
    let key = Query.queryKey todos
    shouldEqual (key == Query.queryKey other) false
    replyInfo (reloadWith { revalidate: [ Query.queryKey todos ] } :: Reply Int) `shouldEqual` { status: 200, location: "", revalidate: (queryName key), value: null }
    replyInfo (respondWith { status: 201, revalidate: [ Query.queryKey todos ] } 7) `shouldEqual`
      { status: 201, location: "", revalidate: (queryName key), value: notNull 7 }
    replyInfo (reply 7) `shouldEqual` { status: 0, location: "", revalidate: "", value: notNull 7 }

  solidIt "the request event exposes cookies, locals and sets cookies" do
    request <- liftEffect (newRequest "https://app.test/" "session=abc%20123; theme=dark")
    userKey <- liftEffect (Request.localKey "user")
    scoped <- liftEffect $ withRequestEventImpl request do
      event <- Request.getRequestEvent >>= maybe' (throw "no request event")
      Request.setLocal userKey { name: "ada" } event
      second <- Request.localKey "user"
      Request.setLocal second unit event
      stored <- Request.getLocal second event
      when (stored /= Just unit) (throw "stored unit was lost")
      nullable <- Request.localKey "user"
      Request.setLocal nullable (null :: Nullable String) event
      storedNull <- Request.getLocal nullable event
      when (storedNull /= Just null) (throw "stored null was lost")
      user <- Request.getLocal userKey event
      Request.setCookie "seen" "yes" {} event
      Request.setCookie "pref" "1" { maxAge: 60, httpOnly: false, sameSite: Request.strict } event
      pure { session: Request.cookie "session" event, theme: Request.cookie "theme" event, user }
    scoped.result `shouldEqual` { session: Just "abc 123", theme: Just "dark", user: Just { name: "ada" } }
    scoped.headers `shouldEqual`
      [ "seen=yes; Path=/; HttpOnly; Secure; SameSite=Lax"
      , "pref=1; Path=/; Max-Age=60; Secure; SameSite=Strict"
      ]

  solidIt "typed registries are request-local and validate values from other bundles" do
    request <- liftEffect (newRequest "https://app.test/" "")
    let
      schema = { name: Codec.string, visits: Codec.int }
      locals = Request.registry @"app" schema
      peer = Request.registry @"app" schema
      other = Request.registry @"other" schema
      incompatible = Request.registry @"app" { name: Codec.int }
      current = Request.getRequestEvent >>= maybe' (throw "no request event")
    first <- liftEffect $ withRequestEventImpl request do
      event <- current
      Request.writeLocal @"name" locals "ada" event
      Request.writeLocal @"visits" locals 2 event
      name <- Request.readLocal @"name" peer event
      visits <- Request.readLocal @"visits" peer event
      absent <- Request.readLocal @"name" other event
      invalid <- Exception.try (Request.readLocal @"name" incompatible event)
      pure { name, visits, absent, rejected: isLeft invalid }
    shouldEqual first.result { name: Just "ada", visits: Just 2, absent: Nothing, rejected: true }
    second <- liftEffect $ withRequestEventImpl request (current >>= Request.readLocal @"name" locals)
    shouldEqual second.result Nothing

  solidIt "outside a request there is no request event" do
    event <- liftEffect Request.getRequestEvent
    isNothing event `shouldEqual` true

  solidIt "status and headers declared while rendering reach the response" do
    request <- liftEffect (newRequest "https://app.test/missing" "")
    let
      notFound = Component.component \_ -> do
        Setup.onServer (httpStatus 404)
        Setup.onServer (httpHeader "cache-control" "no-store")
        pure (text "not found")
    scoped <- liftEffect $ withRequestEventImpl request (SSR.renderToString (Component.element notFound {}))
    render scoped.result >>= shouldEqual true
    scoped.status `shouldEqual` 404

  solidIt "withFlush executes and returns its value on the server" do
    value <- liftEffect (withFlush (pure 42))
    value `shouldEqual` 42

  solidIt "codecs reject prototype pollution, Object.prototype keys, and chain multi-version migrations" do
    let
      protoObj = jsonParser """{"__proto__":{"isAdmin":1}}""" >>= Codec.decode (Codec.derived :: Codec.Codec (Object (Object Int)))
      ctorRec = jsonParser "{}" >>= Codec.decode (Codec.record { constructor: Codec.record {} })
      v1 = Codec.int
      v2 = Codec.record { n: Codec.int }
      v3 = Codec.record { n: Codec.int, tag: Codec.string }
      chained =
        Codec.migrateFrom @"1" v1 (\n -> Right { n, tag: "from-v1" })
          (Codec.migrate @"2" @"3" v2 (\r -> Right { n: r.n, tag: "from-v2" }) v3)
      fromV1 = Codec.decode chained (Codec.encode (Codec.versioned @"1" v1) 7)
      fromV2 = Codec.decode chained (Codec.encode (Codec.versioned @"2" v2) { n: 8 })
      fromV3 = Codec.decode chained (Codec.encode chained { n: 9, tag: "v3" })
      multiCodec = Codec.derivedGeneric :: Codec.Codec MultiArg
      roundTripped = Codec.decode multiCodec (Codec.encode multiCodec (Pair 3 "ok"))
    isLeft protoObj `shouldEqual` true
    isLeft ctorRec `shouldEqual` true
    fromV1 `shouldEqual` Right { n: 7, tag: "from-v1" }
    fromV2 `shouldEqual` Right { n: 8, tag: "from-v2" }
    fromV3 `shouldEqual` Right { n: 9, tag: "v3" }
    roundTripped `shouldEqual` Right (Pair 3 "ok")

  solidIt "idempotent mutations authenticate before decoding and normalize UUID case" do
    runs <- liftEffect (Ref.new 0)
    let
      guarded = Mutation.idempotent (Aff.throwError (Exception.error "unauthorized")) \_ (n :: Int) -> pure n
      echoed = Mutation.idempotent (pure "alice") \_ (n :: Int) -> liftEffect (Ref.modify (_ + 1) runs) $> n
      uuidLower = "550e8400-e29b-41d4-a716-446655440000"
      uuidUpper = "550E8400-E29B-41D4-A716-446655440000"
    authFail <- Aff.attempt (toAffE (rawCall guarded (fromString "not-an-attempt")))
    ( case authFail of
        Left err -> Left (Exception.message err)
        Right _ -> Right unit
    ) `shouldEqual` Left "unauthorized"
    _ <- toAffE (rawCall echoed (Codec.encode (Codec.record { key: Codec.string, input: Codec.int }) { key: uuidLower, input: 5 }))
    _ <- toAffE (rawCall echoed (Codec.encode (Codec.record { key: Codec.string, input: Codec.int }) { key: uuidUpper, input: 5 }))
    liftEffect (Ref.read runs) >>= shouldEqual 1

  solidIt "comma query keys degrade cleanly in revalidate headers" do
    q <- liftEffect (Query.query "comma" (\(x :: { a :: Int, b :: Int }) -> pure (x.a + x.b)))
    let info = replyInfo (reloadWith { revalidate: [ Query.queryKeyFor q { a: 1, b: 2 } ] } :: Reply Int)
    info.revalidate `shouldEqual` queryName (Query.queryKey q)
  where
  maybe' err = case _ of
    Just event -> pure event
    Nothing -> err
  render = case _ of
    Left error -> liftEffect (throw (show error)) :: Aff Boolean
    Right _ -> pure true

foreign import setHeader :: String -> String -> Response -> Effect Unit
