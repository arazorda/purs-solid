-- | The code shown on the site, compiled with it.
module Site.Samples where

import Prelude

import Data.Array as Array
import Data.Maybe (Maybe)
import Data.Tuple.Nested ((/\))
import Effect (Effect)
import Effect.Aff (Aff, launchAff_)
import Effect.Aff.Class (liftAff)
import Effect.Class (liftEffect)
import Effect.Console (log)
import Solid.Action (action)
import Solid.Async (createAsync)
import Solid.Component (component, setup)
import Solid.Control as C
import Solid.DOM.HTML as H
import Solid.JSX (JSX, text)
import Solid.Reactivity (createEffect_, createMemo)
import Solid.Router (Route, createRouter, href, route, routerView)
import Solid.Router.Query (Query, queryServer, useQuery)
import Solid.Setup (onCleanup)
import Solid.Signal (Accessor, createOptimisticFrom, createSignal, get, modify, set)
import Solid.Start.ServerFunction (Read, ServerFunction, serverQuery)
import Solid.Store (at, createStore, eachWhere, focus, items, push, update, value)
import Solid.Store as Store
import Solid.Web (hydrateAt)
import Solid.Web.SSR (hydrationScript, renderToStringAsync)

-- region counter
counter :: JSX
counter = setup do
  count /\ setCount <- createSignal 0
  let doubled = (_ * 2) <$> count
  pure $ H.div { class: "counter" }
    [ H.button
        { onClick: \_ -> modify setCount (_ + 1)
        , class: { big: (_ > 3) <$> count }
        }
        "+1"
    , H.span {} (show <$> count)
    , H.small {} (append "doubled: " <<< show <$> doubled)
    ]

-- endregion

-- region props
link :: Accessor Boolean -> Accessor String -> JSX
link isActive label =
  -- Rejected: a div has no href
  --   H.div { href: "/docs" } []
  -- Rejected: disabled is a Boolean
  --   H.button { disabled: "yes" } []
  H.a { href: "/docs", class: { active: isActive } } label

-- endregion

-- region setup
stepper :: { step :: Int } -> JSX
stepper = component \{ step } -> do
  count /\ setCount <- createSignal 0
  -- Rejected: Setup can't write
  --   set setCount step
  pure $ H.button { onClick: \_ -> modify setCount (_ + step) } (show <$> count)

-- endregion

type User = { name :: String }

fetchUser :: Int -> Aff User
fetchUser id = pure { name: show id }

-- region async
user :: { id :: Accessor Int } -> JSX
user = component \{ id } -> do
  loaded /\ reload <- createAsync (fetchUser <$> id)
  -- Rejected: it may not have loaded
  --   H.h1 {} (_.name <$> loaded)
  pure $ C.await (H.p {} "Loading…") loaded \current ->
    H.div {}
      [ H.h1 {} (_.name <$> current)
      , H.button { onClick: \_ -> reload } "Reload"
      ]

-- endregion

-- region routes
routes :: Array Route
routes =
  [ route @"/users/:id" \params -> H.h1 {} (_.id <$> params)
  , route @"/" \_ ->
      -- Rejected: the path has no param called name
      --   H.a { href: href @"/users/:id" { name: "7" } } "User 7"
      H.a { href: href @"/users/:id" { id: "7" } } "User 7"
  ]

app :: JSX
app = setup do
  router <- createRouter { routes }
  pure $ routerView router \page -> H.main {} [ page ]

-- endregion

-- region elements
card :: { title :: Accessor String, selected :: Accessor Boolean } -> JSX
card { title, selected } =
  H.article { class: { card: true, selected }, "data-testid": "card" }
    [ H.h2 {} title
    , H.p { style: { color: "gray" } }
        [ text "Read ", H.a { href: "/docs" } "the docs" ]
    , H.img { src: "/logo.svg", alt: "" }
    ]

-- endregion

-- region reactivity
greeter :: JSX
greeter = setup do
  name /\ setName <- createSignal "Ada"
  phrase <- createMemo (append "Hello, " <$> name)
  createEffect_ phrase log
  onCleanup $ log "gone"
  pure $ H.button { onClick: \_ -> set setName "Grace" } phrase

-- endregion

type Todo = { id :: Int, title :: String, done :: Boolean }

-- region control
todoList :: Accessor (Array Todo) -> Accessor (Maybe String) -> JSX
todoList todos problem = H.section {}
  [ C.whenElse (Array.null <$> todos)
      (H.p {} "Nothing to do")
      (H.ul {} [ C.forEachBy _.id todos \todo -> H.li {} (_.title <$> todo) ])
  , C.showMaybe problem $ H.p { role: "alert" }
  ]

-- endregion

-- region store
todoStore :: JSX
todoStore = setup do
  state /\ setState <- createStore { todos: [ { id: 1, title: "Write docs", done: false } ] }
  let
    add todo = update setState $ at @"todos" $ push todo
    finish id = update setState $ at @"todos"
      $ eachWhere (\todo -> todo.id == id)
      $ at @"done"
      $ Store.set true
    row todo = H.li
      { onClick: \_ -> get (value (focus @"id" todo)) >>= finish
      , class: { done: value (focus @"done" todo) }
      }
      (value (focus @"title" todo))
  pure $ H.div {}
    [ H.ul {} [ C.forEach (items (focus @"todos" state)) row ]
    , H.button { onClick: \_ -> add { id: 2, title: "Test", done: false } } "Add"
    ]

-- endregion

-- region action
likes :: { saved :: Accessor Int, save :: Int -> Aff Unit } -> JSX
likes = component \{ saved, save } -> do
  shown /\ setShown <- createOptimisticFrom saved
  let
    like = do
      next <- (_ + 1) <$> get shown
      launchAff_ $ action do
        set setShown next -- Follows `saved` again once the save settles.
        liftAff $ save next
  pure $ H.button { onClick: \_ -> like } (show <$> shown)

-- endregion

-- region server
greet :: ServerFunction Read String String
greet = serverQuery \name -> pure $ "Hello, " <> name

greeting :: Query String String
greeting = queryServer greet

hello :: { name :: Accessor String } -> JSX
hello = component \{ name } -> do
  message /\ _ <- useQuery greeting name
  pure $ C.await (H.p {} "Loading…") message (H.p {})

-- endregion

-- region ssr
render :: Aff String
render = do
  html <- renderToStringAsync {} app
  script <- liftEffect $ hydrationScript {}
  pure $ "<head>" <> script <> "</head><div id=\"app\">" <> html <> "</div>"

main :: Effect Unit
main = hydrateAt "app" app
-- endregion
