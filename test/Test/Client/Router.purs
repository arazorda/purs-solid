module Test.Client.Router (spec) where

import Prelude

import DOM.HTML.Indexed.FormMethod (FormMethod(..))
import Data.Foldable (sequence_)
import Data.Maybe (Maybe(..), fromMaybe)
import Data.Tuple.Nested (type (/\), (/\))
import Effect (Effect)
import Effect.Aff (Aff, Milliseconds(..), delay)
import Effect.Class (liftEffect)
import Effect.Ref as Ref
import Solid.Component (setup)
import Solid.Control as C
import Solid.DOM.HTML as H
import Solid.JSX (fragment, text)
import Solid.Reactivity (createEffect_)
import Foreign.Object as Object
import Solid.Router (PreloadIntent(..), Route, createRouter, eagerPreload, href, intentPreload, layout, layoutWith, memoryHistory, pendingLinks, route, routeWith, routerView, tapPreload, useBeforeLeave, useInRouter, useLinkState, useLinkStateWith, useMatch, useNavigate, useNavigateGo, usePreloadRoute, useSearchParam, useSearchParamAll, useSearchParamWith, useSearchParams, viewportPreload)
import Solid.Router.Action (actionUrl, formAction, getField, getFields, onSettled, onSubmit, useSubmissions, useSubmissionsWhere)
import Solid.Router.Query (prefetch, query, queryKey, queryKeyFor, revalidate, revalidateAll, useQuery, useQueryWith)
import Solid.Setup (liftSetup)
import Solid.Signal (createOptimistic, set)
import Solid.Start.Response (redirect, reply)
import Test.Solid (Mounted, catches, click, logged, mount, newLog, shows, wait, write)
import Test.Spec (Spec, describe)
import Test.Spec.Assertions (shouldEqual)

-- | Mounts the routes at a URL, with a function that navigates.
at :: String -> Array Route -> Aff (Mounted /\ (String -> Aff Unit))
at url routes = do
  navigate <- liftEffect $ Ref.new (mempty :: String -> Effect Unit)
  view <- liftEffect do
    history <- memoryHistory url
    router <- createRouter { routes, history }
    pure $ routerView router \page -> setup do
      useNavigate >>= liftSetup <<< flip Ref.write navigate
      pure $ H.main {} [ page ]
  mounted <- mount view
  pure (mounted /\ \to -> liftEffect (Ref.read navigate >>= (_ $ to)) *> wait 5.0)

spec :: Spec Unit
spec = describe "router" do
  catches "href leaves a param unencoded, or an empty segment for a missing one" do
    href @"/" {} `shouldEqual` "/"
    href @"/users/:id/:tab?" { id: "a b/c", tab: Nothing } `shouldEqual` "/users/a%20b%2Fc"
    href @"/users/:id/:tab?" { id: "1", tab: Just "posts" } `shouldEqual` "/users/1/posts"
    href @"/files/*rest" { rest: "docs/read me.md" } `shouldEqual` "/files/docs/read%20me.md"

  catches "new params recreate the page, or don't reach it" do
    log <- newLog
    view /\ go <- at "/users/1"
      [ route @"/users/:id/:tab?" \params -> setup do
          liftSetup $ write log "created"
          pure $ text $ params <#> \{ id, tab } -> id <> " " <> fromMaybe "profile" tab
      ]
    shows "<main>1 profile</main>" view
    go "/users/a%20b/posts"
    shows "<main>a b posts</main>" view
    logged [ "created" ] log
    liftEffect view.dispose

  catches "a layout is recreated when only its child changes" do
    log <- newLog
    view /\ go <- at "/settings/profile"
      [ layout @"/settings" (\_ page -> setup $ liftSetup (write log "layout") $> H.section {} [ page ])
          [ route @"/profile" \_ -> text "profile"
          , route @"/billing" \_ -> text "billing"
          ]
      ]
    shows "<main><section>profile</section></main>" view
    go "/settings/billing"
    shows "<main><section>billing</section></main>" view
    logged [ "layout" ] log
    liftEffect view.dispose

  catches "preload runs after the page, or without its params" do
    log <- newLog
    view /\ go <- at "/"
      [ route @"/" \_ -> text "home"
      , routeWith @"/items/:id" { preload: \{ id } -> write log ("preload " <> id) } \_ -> setup do
          liftSetup $ write log "page"
          pure $ text "item"
      ]
    go "/items/3"
    logged [ "preload 3", "page" ] log
    liftEffect view.dispose

  catches "useMatch keeps its params after the location stops matching" do
    view /\ go <- at "/users/7" [ route @"/*rest" \_ -> setup $ text <<< map show <$> useMatch @"/users/:id" ]
    shows "<main>(Just { id: \"7\" })</main>" view
    go "/about"
    shows "<main>Nothing</main>" view
    liftEffect view.dispose

  catches "a search param isn't decoded, or notifies when another one changes" do
    log <- newLog
    view /\ go <- at "/list?q=a+b"
      [ route @"/list" \_ -> setup do
          q /\ setQ <- useSearchParam "q"
          createEffect_ q (write log <<< show)
          pure $ H.button { onClick: \_ -> setQ (Just "c&d") } "set"
      ]
    logged [ "(Just \"a b\")" ] log
    go "/list?q=a%20b&page=2"
    logged [] log
    click "button" view
    wait 5.0
    logged [ "(Just \"c&d\")" ] log
    liftEffect view.dispose

  catches "useBeforeLeave can't block a navigation, or retry it" do
    pending <- liftEffect $ Ref.new Nothing
    view /\ go <- at "/edit"
      [ route @"/edit" \_ -> setup do
          useBeforeLeave \leave -> leave.preventDefault *> Ref.write (Just leave.retry) pending
          pure $ text "editing"
      , route @"/done" \_ -> text "done"
      ]
    go "/done"
    shows "<main>editing</main>" view
    liftEffect $ Ref.read pending >>= sequence_
    wait 5.0
    shows "<main>done</main>" view
    liftEffect view.dispose

  catches "a query loads once per reader, or keeps a value that was revalidated" do
    log <- newLog
    let
      item = query "item" \id -> delay (Milliseconds 2.0) *> write log ("load " <> id) $> "item " <> id
      items = query "items" \(_ :: Unit) -> write log "load items"
      show' id = setup do
        value /\ _ <- useQuery item id
        pure $ C.await (text "loading") value text
    view /\ go <- at "/1" [ route @"/:id" \params -> let id = _.id <$> params in fragment [ show' id, show' id ] ]
    wait 10.0
    shows "<main>item 1item 1</main>" view
    logged [ "load 1" ] log
    go "/2"
    wait 10.0
    shows "<main>item 2item 2</main>" view
    logged [ "load 2" ] log
    liftEffect $ revalidate [ queryKey item ]
    wait 10.0
    logged [ "load 2" ] log
    liftEffect $ prefetch items unit *> revalidate [ queryKey items ]
    wait 10.0
    logged [ "load items" ] log
    liftEffect view.dispose

  catches "a form action loses its result, its redirect or its optimistic write" do
    saving /\ setSaving <- liftEffect $ createOptimistic false
    let
      rename = formAction "rename" \form -> do
        name <- liftEffect $ getField "name" form
        delay (Milliseconds 10.0)
        pure if name == Just "leave" then redirect "/done" else reply { name }
      submit name = H.form { action: actionUrl rename, method: POST, id: name }
        [ H.input { name: "name", value: name }, H.button {} "go" ]
    view /\ _ <- at "/"
      [ route @"/" \_ -> setup do
          submissions <- useSubmissions rename
          onSubmit rename \_ -> set setSaving true
          pure $ fragment
            [ submit "ada"
            , submit "leave"
            , H.output {} [ text (show <$> saving), text (submissions <#> show <<< map _.result) ]
            ]
      , route @"/done" \_ -> text "done"
      ]
    click "#ada button" view
    pure unit
    wait 20.0
    click "#leave button" view
    wait 20.0
    shows "<main>done</main>" view
    liftEffect view.dispose

  catches "preloadLinks strategies warn or fail, or router anchor props don't render" do
    view <- liftEffect do
      history <- memoryHistory "/"
      router <- createRouter
        { routes:
            [ route @"/" \_ -> H.a { href: "/next", replace: true, noscroll: true, preload: "false" } "next"
            , route @"/next" \_ -> text "arrived"
            ]
        , history
        , preloadLinks: [ intentPreload { delay: 10 }, tapPreload { data: false }, viewportPreload {}, eagerPreload {} ]
        , links: pendingLinks
        }
      pure $ routerView router identity
    mounted <- mount view
    shows """<a href="/next" noscroll="" preload="false" replace="">next</a>""" mounted
    liftEffect mounted.dispose

  catches "layoutWith preload, preloadWith, useLinkState, useSearchParams, or queryKeyFor fail" do
    log <- newLog
    let
      item = query "by-id" \id -> write log ("q:" <> id) $> id
    view /\ go <- at "/sec/1?tag=a&tag=b"
      [ layoutWith @"/sec" { preloadWith: \{ intent } -> write log ("layout:" <> if intent == Initial then "init" else "nav") }
          (\_ page -> H.div {} [ page ])
          [ route @"/1" \_ -> setup do
              inR <- useInRouter
              tags <- useSearchParamAll "tag"
              all /\ setAll <- useSearchParams
              link <- useLinkState (pure "/sec/1")
              _ /\ _ <- useQueryWith { name: "q1" } item (pure "1")
              _ /\ _ <- useQuery item (pure "2")
              exact <- useLinkStateWith { end: true } (pure "/sec")
              _ /\ _ <- useSearchParamWith { replace: true } "tag"
              _ <- useNavigateGo
              _ <- usePreloadRoute
              pure $ H.section {}
                [ H.span {} (all <#> \m -> show inR <> ":" <> fromMaybe "" (Object.lookup "a" m) <> fromMaybe "" (Object.lookup "b" m) <> ":" <> fromMaybe "" (Object.lookup "toString" m))
                , H.p {} (show <$> tags)
                , H.b {} ((\a e -> show a <> "/" <> show e) <$> link.active <*> exact.active)
                , H.button { onClick: \_ -> setAll (Object.fromFoldable [ "a" /\ Just "1", "b" /\ Just "2" ]) } "multi"
                ]
          ]
      ]
    wait 10.0
    logged [ "layout:init", "q:1", "q:2" ] log
    liftEffect $ revalidate [ queryKeyFor item "1" ]
    wait 10.0
    logged [ "q:1" ] log
    liftEffect revalidateAll
    wait 10.0
    logged [ "q:1", "q:2" ] log
    click "button" view
    wait 10.0
    shows "<main><div><section><span>true:12:</span><p>[\"a\",\"b\"]</p><b>true/false</b><button>multi</button></section></div></main>" view
    go "/sec/1?toString=ok&tag=x"
    wait 10.0
    shows "<main><div><section><span>true::ok</span><p>[\"x\"]</p><b>true/false</b><button>multi</button></section></div></main>" view
    liftEffect view.dispose

  catches "FormAction getFields, onSettled, or useSubmissionsWhere fail" do
    log <- newLog
    let
      tagAction = formAction "tag-multi" \form -> do
        tags <- liftEffect $ getFields "tag" form
        pure $ reply tags
    view /\ _ <- at "/"
      [ route @"/" \_ -> setup do
          subs <- useSubmissionsWhere tagAction (const true)
          onSettled tagAction \s -> write log ("settled:" <> show s.result)
          pure $ H.div {}
            [ H.form { action: actionUrl tagAction, method: POST }
                [ H.input { name: "tag", value: "one" }
                , H.input { name: "tag", value: "two" }
                , H.button {} "save"
                ]
            , H.p {} (subs <#> show <<< map _.result)
            ]
      ]
    click "button" view
    wait 20.0
    logged [ "settled:(Just [\"one\",\"two\"])" ] log
    liftEffect view.dispose
