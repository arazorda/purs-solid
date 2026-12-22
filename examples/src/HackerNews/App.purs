module Examples.HackerNews.App
  ( app
  ) where

import Prelude

import DOM.HTML.Indexed.ButtonType (ButtonType(..))
import Data.Array as Array
import Data.Int as Int
import Data.Maybe (Maybe(..), fromMaybe)
import Data.Tuple.Nested ((/\))
import Effect.Exception (message)
import Examples.HackerNews.Sanitize (sanitize)
import Examples.HackerNews.Server (Comment, Story, StoryPage, User)
import Examples.HackerNews.Server as Server
import Solid.Component (setup)
import Solid.Control as C
import Solid.DOM.HTML as H
import Solid.JSX (JSX, empty, reactive, text)
import Solid.Meta as Meta
import Solid.Router (createRouter, href, route, routerView, useSearchParam)
import Solid.Router.Query (Query, queryServer, useQuery)
import Solid.Signal (Accessor, createSignal, modify)
import Solid.Start.Response (httpStatus)

storiesQuery :: Query { feed :: String, page :: Int } (Array Story)
storiesQuery = queryServer Server.stories

storyQuery :: Query Int (Maybe StoryPage)
storyQuery = queryServer Server.story

userQuery :: Query String (Maybe User)
userQuery = queryServer Server.user

app :: JSX
app = setup do
  router <- createRouter
    { routes:
        [ route @"/" \_ -> feedPage "/" "top"
        , route @"/stories/:id" \params -> C.caseOn (Int.fromString <<< _.id) params \id _ -> maybeFound id storyPage
        , route @"/users/:id" \params -> C.caseOn _.id params \id _ -> userPage id
        , route @"/:feed" \params -> C.caseOn _.feed params \feed _ ->
            if Array.elem feed [ "new", "show", "ask", "job" ] then feedPage ("/" <> feed) feed else notFound
        ]
    }
  pure $ routerView router \page -> H.div {}
    [ H.header { class: "header" }
        [ H.nav { class: "inner" }
            [ link "/" "HN", link "/new" "New", link "/show" "Show", link "/ask" "Ask", link "/job" "Jobs" ]
        ]
    , H.main { class: "view" }
        [ C.errored (\err _ -> H.p {} (append "Something went wrong: " <<< message <$> err)) $
            C.loading (H.p { class: "loading" } "Loading…") page
        ]
    ]
  where
  link url label = H.a { href: url } [ H.strong {} (label :: String) ]
  maybeFound id render = case id of
    Just found -> render found
    Nothing -> notFound

feedPage :: String -> String -> JSX
feedPage path feed = setup do
  param /\ _ <- useSearchParam "page"
  let
    page = fromMaybe 1 <<< (_ >>= Int.fromString) <$> param
    pageUrl by = page <#> \n -> path <> "?page=" <> show (n + by)
  stories /\ _ <- useQuery storiesQuery ({ feed, page: _ } <$> page)
  pure $ H.div { class: "news-view" }
    [ Meta.title ("Hacker News | " <> feed)
    , H.div { class: "news-list-nav" }
        [ C.whenElse ((_ > 1) <$> page) (H.a { href: pageUrl (-1) } "< prev") (H.span { class: "disabled" } "< prev")
        , H.span {} (append "page " <<< show <$> page)
        , H.a { href: pageUrl 1 } "more >"
        ]
    , H.ul { class: "news-list" } [ C.await (H.li {} "Loading…") stories \list -> C.forEachBy _.id list storyRow ]
    ]

storyRow :: Accessor Story -> JSX
storyRow row = H.li { class: "news-item" }
  [ H.span { class: "score" } (show <<< _.points <$> row)
  , H.span { class: "title" } [ H.a { href: row <#> \story -> fromMaybe (storyUrl story) story.url } (_.title <$> row) ]
  , H.br {}
  , H.span { class: "meta" }
      [ text (row <#> \story -> "by " <> story.by <> " | ")
      , H.a { href: storyUrl <$> row } (row <#> \story -> show story.comments <> " comments")
      ]
  ]
  where
  storyUrl story = href @"/stories/:id" { id: show story.id }

storyPage :: Int -> JSX
storyPage id = setup do
  loaded /\ _ <- useQuery storyQuery (pure id)
  pure $ C.await (H.p {} "Loading…") loaded \page -> C.showMaybeElse page found notFound
  where
  found page = H.div { class: "item-view" }
    [ Meta.title (append "Hacker News | " <<< _.story.title <$> page)
    , H.h1 {} (_.story.title <$> page)
    , H.p { class: "meta" } (page <#> \{ story } -> show story.points <> " points | by " <> story.by)
    , reactive (page <#> \{ comments } -> commentTree comments id)
    ]

commentTree :: Array Comment -> Int -> JSX
commentTree comments parent = case Array.filter (\comment -> comment.parent == parent) comments of
  [] -> empty
  replies -> H.ul { class: "comment-children" } (commentView comments <$> replies)

commentView :: Array Comment -> Comment -> JSX
commentView comments comment = setup do
  open /\ setOpen <- createSignal true
  pure $ H.li { class: "comment" }
    [ H.div { class: "by" } [ H.a { href: href @"/users/:id" { id: comment.by } } comment.by ]
    , H.div { class: "text", innerHTML: sanitize comment.html } []
    , if Array.any (\reply -> reply.parent == comment.id) comments then
        H.div {}
          [ H.button { type: ButtonButton, class: "toggle", onClick: \_ -> modify setOpen not }
              (open <#> if _ then "[-]" else "[+] comments collapsed")
          , C.when open (commentTree comments comment.id)
          ]
      else empty
    ]

userPage :: String -> JSX
userPage id = setup do
  loaded /\ _ <- useQuery userQuery (pure id)
  pure $ C.await (H.p {} "Loading…") loaded \user -> C.showMaybeElse user found notFound
  where
  found user = H.section { class: "user-view" }
    [ Meta.title ("Hacker News | " <> id)
    , H.h1 {} ("User: " <> id)
    , H.p {} (user <#> \{ karma } -> "Karma: " <> show (fromMaybe 0 karma))
    , H.div { innerHTML: sanitize <<< fromMaybe "" <<< _.about <$> user } []
    ]

notFound :: JSX
notFound = setup $ httpStatus 404 $> H.h1 {} "Not found"
