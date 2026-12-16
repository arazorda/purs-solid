module Test.Core.Router
  ( spec
  ) where

import Prelude
import Solid.Refined (urlOrHash)

import Data.Argonaut.Core (fromString, toString)
import Data.Array as Array
import Data.Either (either)
import Data.Foldable (traverse_)
import Data.Maybe (Maybe(..), fromMaybe, maybe)
import Data.Tuple.Nested ((/\))
import Effect.Aff (Aff, Milliseconds(..), delay, throwError)
import Effect.Class (liftEffect)
import Effect.Exception (error)
import Effect.Ref as Ref
import Solid.Action (createOptimistic, setOptimistic)
import Solid.Setup (shared)
import Solid.Control as Control
import Solid.DOM.HTML as H
import Solid.Event as Event
import Solid.JSX (JSX, text)
import Solid.Reactivity (createEffect_)
import Solid.Refined as Refined
import Solid.Router (href)
import Solid.Router as Router
import Solid.Router.Action (onSettled, onSubmit, routerAction, useSubmit, useSubmissions)
import Solid.Router.Query (Query, revalidate, createQuery)
import Solid.Router.Query as Query
import Solid.Router.Search (searchParams, setSearch, useSearch)
import Solid.Scope as Scope
import Solid.Signal (getCommitted)
import Solid.Start.Response (redirect, reply)
import Solid.Unsafe (liftSetup)
import Solid.Unsafe as Unsafe
import Test.Core.Router.Admin as Admin
import Test.Solid (Mounted, click, html, mount, query, settle, solidIt, waitForHtml)
import Test.Spec (Spec, describe)
import Test.Spec.Assertions (shouldEqual)
import Web.DOM.Element (getAttribute, toNode)
import Web.DOM.Node (textContent)

withRouter :: String -> Array Router.Route -> Aff { mounted :: Mounted, navigate :: Ref.Ref (Maybe Router.Navigate) }
withRouter url routes = do
  navigateRef <- liftEffect (Ref.new Nothing)
  history <- liftEffect (Router.memoryHistory url)
  router <- liftEffect (Router.createRouter { routes, history })
  let
    view = Router.routerView router \content -> do
      nav <- Router.useNavigate
      shared (liftSetup (Ref.write (Just nav) navigateRef))
      pure (H.main {} [ content ])
  mounted <- mount view
  pure { mounted, navigate: navigateRef }

go :: Ref.Ref (Maybe Router.Navigate) -> String -> Aff Unit
go ref to = do
  nav <- liftEffect (Ref.read ref)
  case nav of
    Just n -> liftEffect (Router.navigate n to)
    Nothing -> throwError (error "router not mounted")
  settle
  delay (Milliseconds 5.0)
  settle

user :: Router.RouteProps (id :: String, tab :: Maybe String) -> JSX
user props = H.p {}
  [ text "user "
  , text (_.id <$> props.params)
  , text " / "
  , text (fromMaybe "profile" <<< _.tab <$> props.params)
  ]

countingQuery :: String -> Aff { query :: Query String String, loads :: Ref.Ref Int }
countingQuery name = do
  loads <- liftEffect (Ref.new 0)
  let
    load id = do
      liftEffect (Ref.modify_ (_ + 1) loads)
      delay (Milliseconds 2.0)
      pure ("item " <> id)
  cached <- liftEffect (Query.query name (Unsafe.load <<< load))
  pure { query: cached, loads }

itemRoutes :: Query String String -> Array Router.Route
itemRoutes q =
  [ Router.route @"/" \_ -> pure (text "home")
  , Router.route @"/items/:id" \props -> do
      item /\ _ <- createQuery q (_.id <$> props.params)
      pure (Control.await (text "loading") item (H.p {}))
  ]

waitLoad :: Aff Unit
waitLoad = settle *> delay (Milliseconds 10.0) *> settle

spec :: Spec Unit
spec = describe "Solid.Router" do
  describe "href" do
    solidIt "builds URLs from typed params" do
      Refined.href (href @"/users/:id/:tab?" { id: "42", tab: Nothing }) `shouldEqual` "/users/42"
      Refined.href (href @"/users/:id/:tab?" { id: "a b", tab: Just "posts" }) `shouldEqual` "/users/a%20b/posts"
      Refined.href (href @"/files/*rest" { rest: "docs/read me.md" }) `shouldEqual` "/files/docs/read%20me.md"
      Refined.href (href @"/" {}) `shouldEqual` "/"
      Refined.href (href @"/items/:id<int>/:page<int>?" { id: 42, page: Just 2 }) `shouldEqual` "/items/42/2"

  solidIt "renders the matched route with its typed params" do
    r <- withRouter "/users/7"
      [ Router.route @"/" \_ -> pure (text "home")
      , Router.route @"/users/:id/:tab?" \props -> pure (user props)
      ]
    html r.mounted >>= shouldEqual "<main><p>user 7 / profile</p></main>"
    liftEffect r.mounted.dispose

  solidIt "navigation updates the view and params reactively" do
    created <- liftEffect (Ref.new 0)
    r <- withRouter "/"
      [ Router.route @"/" \_ -> pure (text "home")
      , Router.route @"/users/:id/:tab?" \props -> do
          shared (liftSetup (Ref.modify_ (_ + 1) created))
          pure (user props)
      ]
    html r.mounted >>= shouldEqual "<main>home</main>"
    go r.navigate (Refined.href (href @"/users/:id/:tab?" { id: "1", tab: Nothing }))
    html r.mounted >>= shouldEqual "<main><p>user 1 / profile</p></main>"
    go r.navigate (Refined.href (href @"/users/:id/:tab?" { id: "2", tab: Just "posts" }))
    html r.mounted >>= shouldEqual "<main><p>user 2 / posts</p></main>"
    -- Same route: the component is reused.
    liftEffect (Ref.read created) >>= shouldEqual 1
    liftEffect r.mounted.dispose

  solidIt "keeps the router in a keyed page branch and disposes it on navigation" do
    r <- withRouter "/items/1"
      [ Router.route @"/items/:id<int>" $ Router.page \params ->
          Router.branch (Just <<< _.id <$> params)
            ( \id -> do
                location <- Router.useLocation
                pure (H.p {} ((show id <> _) <$> Router.pathname location))
            )
            (text "missing")
      ]
    html r.mounted >>= shouldEqual "<main><p>1/items/1</p></main>"
    go r.navigate "/items/2"
    html r.mounted >>= shouldEqual "<main><p>2/items/2</p></main>"
    liftEffect r.mounted.dispose

  solidIt "layout routes render the matched child" do
    r <- withRouter "/settings/profile"
      [ Router.layout @"/settings"
          (\props -> pure (H.section {} [ text "settings:", props.children ]))
          [ Router.route @"/profile" \_ -> pure (text "profile")
          , Router.route @"/billing" \_ -> pure (text "billing")
          ]
      ]
    html r.mounted >>= shouldEqual "<main><section>settings:profile</section></main>"
    go r.navigate "/settings/billing"
    html r.mounted >>= shouldEqual "<main><section>settings:billing</section></main>"
    liftEffect r.mounted.dispose

  solidIt "plain links navigate and the active link is marked" do
    r <- withRouter "/"
      [ Router.route @"/" \_ -> pure (H.a { href: href @"/users/:id/:tab?" { id: "9", tab: Nothing } } "open")
      , Router.route @"/users/:id/:tab?" \props -> pure (H.div {} [ user props, H.a { id: "self", href: urlOrHash "/users/9" } "me" ])
      ]
    link <- query "a" r.mounted >>= maybe (throwError (error "no link")) pure
    liftEffect (click link)
    settle
    delay (Milliseconds 5.0)
    profile <- query "main p" r.mounted >>= maybe (throwError (error "no user profile")) pure
    liftEffect (textContent (toNode profile)) >>= shouldEqual "user 9 / profile"
    self <- query "#self" r.mounted >>= maybe (throwError (error "no active link")) pure
    liftEffect (getAttribute "data-active" self) >>= shouldEqual (Just "")
    liftEffect (getAttribute "aria-current" self) >>= shouldEqual (Just "page")
    liftEffect r.mounted.dispose

  describe "Solid.Router.Query" do
    solidIt "back navigation reuses the cached value" do
      q <- countingQuery "backItem"
      r <- withRouter "/" (itemRoutes q.query)
      go r.navigate "/items/1"
      waitLoad
      html r.mounted >>= shouldEqual "<main><p>item 1</p></main>"
      go r.navigate "/"
      html r.mounted >>= shouldEqual "<main>home</main>"
      nav <- liftEffect (Ref.read r.navigate)
      liftEffect (maybe (pure unit) (\n -> Router.go n (-1)) nav)
      waitLoad
      html r.mounted >>= shouldEqual "<main><p>item 1</p></main>"
      liftEffect (Ref.read q.loads) >>= shouldEqual 1
      liftEffect r.mounted.dispose

    solidIt "each argument is cached separately" do
      q <- countingQuery "argItem"
      r <- withRouter "/items/1" (itemRoutes q.query)
      waitLoad
      go r.navigate "/items/2"
      waitLoad
      html r.mounted >>= shouldEqual "<main><p>item 2</p></main>"
      go r.navigate "/items/1"
      waitLoad
      html r.mounted >>= shouldEqual "<main><p>item 1</p></main>"
      liftEffect (Ref.read q.loads) >>= shouldEqual 2
      liftEffect r.mounted.dispose

    solidIt "revalidate reloads the value on screen" do
      q <- countingQuery "revalidatedItem"
      r <- withRouter "/items/1" (itemRoutes q.query)
      waitLoad
      liftEffect (Ref.read q.loads) >>= shouldEqual 1
      liftEffect (revalidate q.query)
      waitLoad
      liftEffect (Ref.read q.loads) >>= shouldEqual 2
      html r.mounted >>= shouldEqual "<main><p>item 1</p></main>"
      liftEffect r.mounted.dispose

  describe "actions" do
    solidIt "useSubmit delivers results while mounted and suppresses callbacks after a redirect" do
      results <- liftEffect (Ref.new [])
      let
        rename = routerAction "rename" \name -> pure (if name == "" then redirect (href @"/done" {}) else reply ("renamed " <> name))
        page = Router.page \_ -> do
          run <- useSubmit Event.Queue rename
          submissions <- useSubmissions rename
          let submit name = run name (either (const (pure unit)) \result -> void (Event.modifyRef (_ <> [ result ]) results))
          pure $ H.div {}
            [ H.button { id: "go", onClick: Event.handler \_ -> submit "ada" } "go"
            , H.button { id: "leave", onClick: Event.handler \_ -> submit "" } "leave"
            , text (submissions <#> \list -> show (Array.length list) <> " " <> show (_.result <$> list))
            ]
      r <- withRouter "/" [ Router.route @"/" page, Router.route @"/done" \_ -> pure (text "done") ]
      query "#go" r.mounted >>= traverse_ (liftEffect <<< click)
      waitLoad
      liftEffect (Ref.read results) >>= shouldEqual [ Just "renamed ada" ]
      html r.mounted >>= shouldEqual """<main><div><button id="go">go</button><button id="leave">leave</button>1 [(Just "renamed ada")]</div></main>"""
      query "#leave" r.mounted >>= traverse_ (liftEffect <<< click)
      waitLoad
      liftEffect (Ref.read results) >>= shouldEqual [ Just "renamed ada" ]
      html r.mounted >>= shouldEqual "<main>done</main>"

  describe "route data and navigation" do
    solidIt "int params match integers only and arrive as Int" do
      r <- withRouter "/items/41"
        [ Router.route @"/items/:id<int>" \props -> pure (text (show <<< (_ + 1) <<< _.id <$> props.params))
        , Router.route @"/items/:slug" \props -> pure (text (("slug " <> _) <<< _.slug <$> props.params))
        ]
      html r.mounted >>= shouldEqual "<main>42</main>"
      go r.navigate "/items/abc"
      html r.mounted >>= shouldEqual "<main>slug abc</main>"
      liftEffect r.mounted.dispose

    solidIt "preload runs with the typed params before the route renders" do
      seen <- liftEffect (Ref.new [])
      r <- withRouter "/"
        [ Router.route @"/" \_ -> pure (text "home")
        , Router.routeWith @"/items/:id<int>" { preload: \{ params } -> Ref.modify_ (_ <> [ params.id ]) seen }
            \_ -> pure (text "item")
        ]
      go r.navigate "/items/3"
      html r.mounted >>= shouldEqual "<main>item</main>"
      liftEffect (Ref.read seen) >>= shouldEqual [ 3 ]
      liftEffect r.mounted.dispose

    solidIt "lazy layouts load their child routes on first match" do
      r <- withRouter "/"
        [ Router.route @"/" \_ -> pure (text "home")
        , Router.layoutLazy @"/admin" (Router.lazyRoutes Admin.routes) \props -> pure (H.section {} [ props.children ])
        ]
      go r.navigate "/admin/users"
      waitForHtml "<main><section>admin users</section></main>" r.mounted
      liftEffect r.mounted.dispose

    solidIt "useMatch gives the typed params while the location matches" do
      r <- withRouter "/users/7"
        [ Router.route @"*rest" \_ -> do
            match <- Router.useMatch @"/users/:id<int>"
            pure (text (show <$> match))
        ]
      html r.mounted >>= shouldEqual "<main>(Just { id: 7 })</main>"
      go r.navigate "/about"
      waitLoad
      html r.mounted >>= shouldEqual "<main>Nothing</main>"
      go r.navigate "/users/x"
      waitLoad
      html r.mounted >>= shouldEqual "<main>Nothing</main>"
      liftEffect r.mounted.dispose

    solidIt "search tracks only declared fields and decodes repeated values in order" do
      seen <- liftEffect (Ref.new [])
      r <- withRouter "/list?tag=a+b&tag=%2B"
        [ Router.route @"/list" \_ -> do
            search <- useSearch @(tag :: Array String)
            shared $ createEffect_ (searchParams search) \params -> Scope.modifyRef (_ <> [ params.tag ]) seen
            pure (text "list")
        ]
      go r.navigate "/list?tag=a%20b&tag=%2B&other=1"
      go r.navigate "/list?tag=%2B&tag=a+b&other=1"
      liftEffect (Ref.read seen) >>= shouldEqual [ [ "a b", "+" ], [ "+", "a b" ] ]
      liftEffect r.mounted.dispose

    solidIt "navigation state, search params and link state" do
      r <- withRouter "/list?tag=a&tag=b"
        [ Router.route @"/list" \_ -> do
            location <- Router.useLocation
            search <- useSearch @(tag :: Array String, page :: Maybe Int)
            link <- Router.useLinkState (pure "/list")
            pure $ H.div {}
              [ text (show <<< _.tag <$> searchParams search)
              , text (show <<< map toString <$> Router.locationState location)
              , text (link.current <#> \c -> if c then " current" else "")
              , H.button { id: "page", onClick: Event.handler \_ -> setSearch search { page: Just 2 } } ""
              , H.button { id: "tags", onClick: Event.handler \_ -> setSearch search { tag: [ "x", "y" ], page: Nothing } } ""
              , text (show <<< _.page <$> searchParams search)
              ]
        ]
      let buttons = """<button id="page"></button><button id="tags"></button>"""
      html r.mounted >>= shouldEqual ("""<main><div>["a","b"]Nothing""" <> buttons <> """Nothing</div></main>""")
      query "#page" r.mounted >>= traverse_ (liftEffect <<< click)
      waitLoad
      html r.mounted >>= shouldEqual ("""<main><div>["a","b"]Nothing""" <> buttons <> """(Just 2)</div></main>""")
      query "#tags" r.mounted >>= traverse_ (liftEffect <<< click)
      waitLoad
      html r.mounted >>= shouldEqual ("""<main><div>["x","y"]Nothing""" <> buttons <> """Nothing</div></main>""")
      nav <- liftEffect (Ref.read r.navigate)
      liftEffect (traverse_ (\n -> Router.navigateWith { state: fromString "hi" } n "/list") nav)
      waitLoad
      html r.mounted >>= shouldEqual ("""<main><div>[](Just (Just "hi")) current""" <> buttons <> """Nothing</div></main>""")
      liftEffect r.mounted.dispose

    solidIt "useBeforeLeave can block a navigation and retry it" do
      pending <- liftEffect (Ref.new Nothing)
      r <- withRouter "/edit"
        [ Router.route @"/edit" \_ -> do
            Router.useBeforeLeave \leave -> do
              held <- Ref.read pending
              case held of
                Nothing -> leave.preventDefault *> Ref.write (Just leave.forceRetry) pending
                Just _ -> pure unit
            pure (text "editing")
        , Router.route @"/done" \_ -> pure (text "done")
        ]
      go r.navigate "/done"
      html r.mounted >>= shouldEqual "<main>editing</main>"
      liftEffect (Ref.read pending) >>= traverse_ liftEffect
      waitLoad
      html r.mounted >>= shouldEqual "<main>done</main>"
      liftEffect r.mounted.dispose

  solidIt "onSubmit makes optimistic writes; onSettled sees every run (including Unit replies)" do
    settled <- liftEffect (Ref.new [])
    unitResults <- liftEffect (Ref.new [])
    saving /\ setSaving <- liftEffect (createOptimistic false)
    let
      save = routerAction "save" (\n -> delay (Milliseconds 10.0) $> reply (n * 2))
      ping = routerAction "ping" (\_ -> pure (reply unit))
      page = Router.page \_ -> do
        onSubmit save \_ -> setOptimistic setSaving true
        onSettled save \s -> void (Event.modifyRef (_ <> [ s.result ]) settled)
        onSettled ping \s -> void (Event.modifyRef (_ <> [ s.result ]) unitResults)
        run <- useSubmit Event.Queue save
        runPing <- useSubmit Event.Queue ping
        pure $ H.div {}
          [ H.button { id: "save", onClick: Event.handler \_ -> run 21 (const (pure unit)) } (show <$> saving)
          , H.button { id: "ping", onClick: Event.handler \_ -> runPing unit (const (pure unit)) } "ping"
          ]
    r <- withRouter "/" [ Router.route @"/" page ]
    query "#save" r.mounted >>= traverse_ (liftEffect <<< click)
    settle
    during <- liftEffect (getCommitted saving)
    delay (Milliseconds 30.0)
    query "#ping" r.mounted >>= traverse_ (liftEffect <<< click)
    waitLoad
    after <- liftEffect (getCommitted saving)
    { during, after } `shouldEqual` { during: true, after: false }
    liftEffect (Ref.read settled) >>= shouldEqual [ Just 42 ]
    liftEffect (Ref.read unitResults) >>= shouldEqual [ Just unit ]
    liftEffect r.mounted.dispose
