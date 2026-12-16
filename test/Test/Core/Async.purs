module Test.Core.Async
  ( spec
  ) where

import Prelude

import Data.Argonaut.Core (fromString, toString)
import Data.Argonaut.Core as Json
import Data.Array as Array
import Data.Either (Either(..), isLeft)
import Data.Foldable (for_)
import Data.Maybe (Maybe(..))
import Data.Tuple.Nested ((/\))
import Effect.Aff (Aff, Milliseconds(..), delay, error, forkAff, joinFiber, killFiber, throwError, try)
import Effect.Class (liftEffect)
import Effect.Exception (message)
import Effect.Ref as Ref
import Solid.Async (createAsync, createAsyncFrom, createAsyncWith, isPending, refreshAff, resolve, until, untilWith)
import Solid.Async as Async
import Solid.Boundary as Boundary
import Solid.Browser as Browser
import Solid.Codec as Codec
import Solid.Component as Component
import Solid.Control as Control
import Solid.DOM.HTML as H
import Solid.JSX (text)
import Solid.KeyedArray as Keyed
import Solid.Refined as Refined
import Solid.Signal (Accessor, createSignal, getCommitted, set)
import Solid.Store as Store
import Solid.Unsafe (createRoot, createRootWith)
import Solid.Unsafe as Unsafe
import Test.Solid (mountFirstText, settle, solidIt, waitForHtml)
import Test.Spec (Spec, describe)
import Test.Spec.Assertions (shouldEqual)

fetchUser :: Ref.Ref (Array Int) -> Int -> Aff String
fetchUser finished id = do
  delay (Milliseconds 20.0)
  liftEffect (Ref.modify_ (_ <> [ id ]) finished)
  pure ("user-" <> show id)

spec :: Spec Unit
spec = describe "Solid.Async" do
  solidIt "round-trips generated nested sums and rejects malformed tags and versions" do
    let
      item = Codec.either Codec.int (Codec.maybe Codec.string)
      current = Codec.migrate @"1" @"2" Codec.int (Right <<< Left) item
    for_ (Array.range (-128) 128) \n -> do
      let values = [ Left n, Right Nothing, Right (Just ("value-" <> show n)) ]
      for_ values \value -> shouldEqual (Boundary.parse current (Boundary.stringify current value)) (Right value)
      shouldEqual (Codec.decode current (Codec.encode (Codec.versioned @"1" Codec.int) n)) (Right (Left n))
    shouldEqual (Boundary.parse item "{\"tag\":\"Left\",\"value\":7}") (Right (Left 7))
    for_ [ "{}", "null", "{\"version\":\"3\",\"value\":4}", "{\"version\":\"2\",\"value\":4}", "{\"version\":\"2\",\"value\":{\"tag\":\"wrong\",\"value\":4}}" ] \raw ->
      shouldEqual (isLeft (Boundary.parse current raw)) true

  solidIt "checks refined values on every decode, including stored text" do
    shouldEqual (isLeft (Boundary.parse Refined.userIdCodec "0")) true
    shouldEqual (isLeft (Refined.nonEmptyString "  ")) true
    shouldEqual (isLeft (Refined.email "a..b@example.test")) true
    shouldEqual (Refined.emailAddress <$> Refined.email "a+b@example.test") (Right "a+b@example.test")
    for_ [ "javascript:alert(1)", "java\nscript:hello", "data:text/html,hi", "//outside.test", "/\\outside.test", "https://a@b.test" ] \raw ->
      shouldEqual (isLeft (Codec.decode Refined.safeUrlCodec (Json.fromString raw))) true
    for_ [ "/posts/1", "https://example.test?a=1", "../next", "#anchor" ] \raw ->
      shouldEqual (Refined.href <$> Refined.safeUrl raw) (Right raw)
    liftEffect (Boundary.writeStorage Codec.int "test-count" 7) >>= shouldEqual (Right unit)
    liftEffect (Boundary.readStorage Codec.int "test-count") >>= shouldEqual (Right (Just 7))
    wrong <- liftEffect (Boundary.readStorage Codec.string "test-count")
    shouldEqual (isLeft wrong) true

  solidIt "record and array codecs validate each field and report the failing path" do
    let
      row = Codec.record { id: Codec.int, active: Codec.boolean }
      rows = Codec.array row
      values = [ { id: 1, active: true }, { id: 2, active: false } ]
      checked = Codec.decodeKeyedArray @"id" row
      malformed = Codec.array (Codec.record { id: Codec.int, active: Codec.string })
    shouldEqual (Codec.decode rows (Codec.encode rows values)) (Right values)
    shouldEqual (Keyed.keys <$> checked (Codec.encode rows values)) (Right [ 1, 2 ])
    shouldEqual (Keyed.keys <$> checked (Codec.encode rows (values <> values))) (Left "duplicate key")
    shouldEqual (Codec.decode rows (Codec.encode malformed [ { id: 1, active: "yes" } ])) (Left "[0] active: expected boolean")
    shouldEqual (Codec.decode row (Codec.encode (Codec.record { active: Codec.boolean }) { active: true })) (Left "id: missing field")
    shouldEqual (Codec.decode Codec.int (Json.fromNumber 3.5)) (Left "expected 32-bit integer")
    shouldEqual (Codec.decode Codec.int (Json.fromNumber 2147483648.0)) (Left "expected 32-bit integer")

  solidIt "sum codecs preserve both branches and distinguish each level of absence" do
    let result = Codec.either Codec.string Codec.int
    shouldEqual (Codec.decode result (Codec.encode result (Left "error"))) (Right (Left "error"))
    shouldEqual (Codec.decode result (Codec.encode result (Right 42))) (Right (Right 42))
    shouldEqual (isLeft (Codec.decode result (Json.fromArray [ Json.jsonNull, Json.fromString "bad tag" ]))) true
    let nested = Codec.array (Codec.maybe (Codec.maybe Codec.string))
    let values = [ Nothing, Just Nothing, Just (Just "present") ]
    shouldEqual (Codec.decode nested (Codec.encode nested values)) (Right values)
    shouldEqual (isLeft (Codec.decode (Codec.maybe Codec.int) (Codec.encode (Codec.array Codec.int) [ 1, 2 ]))) true

  solidIt "createAsync runs the Aff and resolves with its value" do
    finished <- liftEffect (Ref.new [])
    user <- liftEffect $ createRoot \_ -> do
      userId /\ _ <- createSignal 1
      user /\ _ <- createAsync (Unsafe.load <<< fetchUser finished <$> userId)
      pure user
    resolve user >>= shouldEqual "user-1"

  solidIt "superseded requests are cancelled, not just ignored" do
    finished <- liftEffect (Ref.new [])
    parts <- liftEffect $ createRoot \_ -> do
      userId /\ setUserId <- createSignal 1
      user /\ _ <- createAsync (Unsafe.load <<< fetchUser finished <$> userId)
      pure { user, setUserId }
    delay (Milliseconds 5.0)
    liftEffect (set parts.setUserId 2)
    delay (Milliseconds 5.0)
    liftEffect (set parts.setUserId 3)
    resolve parts.user >>= shouldEqual "user-3"
    delay (Milliseconds 40.0)
    liftEffect (Ref.read finished) >>= shouldEqual [ 3 ]

  solidIt "createAsyncFrom waits for the async values its work depends on" do
    parts <- liftEffect $ createRoot \_ -> do
      userId /\ setUserId <- createSignal 1
      user /\ _ <- createAsync (userId <#> \id -> Async.delay (Milliseconds 5.0) $> ("user-" <> show id))
      posts /\ _ <- createAsyncFrom (user <#> \name -> Async.delay (Milliseconds 5.0) $> [ name <> "/post" ])
      pure { posts, setUserId }
    resolve parts.posts >>= shouldEqual [ "user-1/post" ]
    liftEffect (set parts.setUserId 2)
    delay (Milliseconds 30.0)
    resolve parts.posts >>= shouldEqual [ "user-2/post" ]

  solidIt "loadingScope lets nested components suspend under one shared Loading boundary" do
    let
      leaf = Component.component \props ->
        pure (H.span {} (show <$> Control.suspend props.boundary props.value))
      parent = Component.component \_ -> do
        a /\ _ <- createAsync (pure (Async.delay (Milliseconds 5.0) $> 10))
        b /\ _ <- createAsync (pure (Async.delay (Milliseconds 10.0) $> 20))
        pure $ Control.loadingScope (text "waiting") \boundary ->
          H.div {}
            [ Component.element leaf { boundary, value: a }
            , Component.element leaf { boundary, value: b }
            ]
    { mounted, first } <- mountFirstText (Component.element parent {})
    first `shouldEqual` "waiting"
    waitForHtml "<div><span>10</span><span>20</span></div>" mounted
    liftEffect mounted.dispose

  solidIt "Browser.idle and Browser.now compose inside Load" do
    elapsed <-
      liftEffect
        ( createRoot \_ -> createAsync
            ( pure do
                t0 <- Async.perform Browser.now
                Browser.idle
                t1 <- Async.perform Browser.now
                pure (t1 >= t0)
            )
        ) >>= \(res /\ _) -> resolve res
    elapsed `shouldEqual` true

  solidIt "isPending is true while a change is in flight" do
    finished <- liftEffect (Ref.new [])
    parts <- liftEffect $ createRoot \_ -> do
      userId /\ setUserId <- createSignal 1
      user /\ _ <- createAsync (Unsafe.load <<< fetchUser finished <$> userId)
      pure { user, setUserId }
    _ <- resolve parts.user
    liftEffect (set parts.setUserId 2)
    settle
    pendingDuring <- liftEffect (getCommitted (isPending parts.user))
    _ <- resolve parts.user
    delay (Milliseconds 30.0)
    pendingAfter <- liftEffect (getCommitted (isPending parts.user))
    { pendingDuring, pendingAfter } `shouldEqual` { pendingDuring: true, pendingAfter: false }

  solidIt "refreshAff re-runs the work with unchanged inputs" do
    finished <- liftEffect (Ref.new [])
    parts <- liftEffect $ createRoot \_ -> do
      userId /\ _ <- createSignal 7
      user /\ refreshUser <- createAsync (Unsafe.load <<< fetchUser finished <$> userId)
      pure { user, refreshUser }
    _ <- resolve parts.user
    refreshAff parts.refreshUser >>= shouldEqual "user-7"
    liftEffect (Ref.read finished) >>= shouldEqual [ 7, 7 ]

  solidIt "a failing Aff rejects resolve" do
    user <- liftEffect $ createRoot \_ -> do
      trigger /\ _ <- createSignal unit
      user /\ _ <- createAsync (trigger $> Unsafe.load (throwError (error "offline") :: Aff String))
      pure user
    result <- try (resolve user)
    isLeft result `shouldEqual` true

  solidIt "until waits for the predicate to hold" do
    count /\ setCount <- liftEffect (createSignal 0)
    waiting <- forkAff (until ((\n -> if n > 2 then Just n else Nothing) <$> count))
    liftEffect (set setCount 1)
    settle
    liftEffect (set setCount 3)
    joinFiber waiting >>= shouldEqual 3

  solidIt "until fails after its timeout" do
    result <- try (untilWith { timeout: Milliseconds 10.0 } (pure Nothing :: Accessor (Maybe Int)))
    isLeft result `shouldEqual` true

  solidIt "killing an until fiber stops waiting" do
    count /\ setCount <- liftEffect (createSignal 0)
    waiting <- forkAff (until ((\n -> if n > 0 then Just n else Nothing) <$> count))
    killFiber (error "no longer needed") waiting
    liftEffect (set setCount 1)
    settle
    result <- try (joinFiber waiting)
    isLeft result `shouldEqual` true

  solidIt "loadingValue shows until the first value arrives" do
    parts <- liftEffect $ createRootWith { id: "async" } \_ -> do
      user /\ _ <- createAsyncWith { loadingValue: "…" } (pure (Async.delay (Milliseconds 10.0) $> "ada"))
      pure user
    first <- liftEffect (getCommitted parts)
    delay (Milliseconds 20.0)
    settle
    later <- liftEffect (getCommitted parts)
    { first, later } `shouldEqual` { first: "…", later: "ada" }

  solidIt "selectors wait for their first async value" do
    selected <- liftEffect $ createRoot \_ -> do
      source /\ _ <- createAsync (pure (Async.delay (Milliseconds 5.0) $> 7))
      Store.createSelector identity source
    resolve (selected 7) >>= shouldEqual true
    resolve (selected 3) >>= shouldEqual false

  solidIt "refreshAff decodes the wire value and rejects failed decodes" do
    let
      codec = Async.withCodec $ Unsafe.codec (fromString <<< _.name) \json -> case toString json of
        Just "Ada" -> Right { name: "Ada" }
        _ -> Left "unexpected name"
    next <- liftEffect (Ref.new { name: "Ada" })
    user /\ refreshUser <- liftEffect $ createRoot \_ ->
      createAsyncWith { ssr: codec } (pure (Unsafe.load (liftEffect (Ref.read next))))
    resolve user >>= shouldEqual { name: "Ada" }
    refreshAff refreshUser >>= shouldEqual { name: "Ada" }
    liftEffect (Ref.write { name: "Grace" } next)
    failure <- try (refreshAff refreshUser)
    shouldEqual
      ( case failure of
          Left err -> message err
          Right _ -> "accepted"
      )
      "purs-solid: could not decode server value: unexpected name"

  solidIt "killing a fiber awaiting resolve disposes its watcher cleanly" do
    { slow, dispose } <- liftEffect $ createRoot \dispose -> do
      slow /\ _ <- createAsync (pure (Async.delay (Milliseconds 50.0) $> "done"))
      pure { slow, dispose }
    fiber <- forkAff (resolve slow)
    delay (Milliseconds 5.0)
    killFiber (error "cancelled") fiber
    outcome <- try (joinFiber fiber)
    liftEffect dispose
    isLeft outcome `shouldEqual` true
