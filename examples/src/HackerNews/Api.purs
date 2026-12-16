module Examples.HackerNews.Api
  ( Feed(..)
  , parseFeed
  , feedPath
  , feedHref
  , feedLabel
  , module Exports
  , apiFeed
  ) where

import Prelude

import Data.Maybe (Maybe(..))
import Examples.HackerNews.Server (Comment, Story, StoryPage, User) as Exports
import Solid.Refined (SafeUrl)
import Solid.Router.Path (href)

data Feed = Top | New | ShowHN | Ask | Jobs

derive instance Eq Feed

parseFeed :: String -> Maybe Feed
parseFeed = case _ of
  "new" -> Just New
  "show" -> Just ShowHN
  "ask" -> Just Ask
  "job" -> Just Jobs
  _ -> Nothing

feedPath :: Feed -> String
feedPath = case _ of
  Top -> "/"
  New -> "/new"
  ShowHN -> "/show"
  Ask -> "/ask"
  Jobs -> "/job"

feedHref :: Feed -> SafeUrl
feedHref = case _ of
  Top -> href @"/" {}
  New -> href @"/:feed" { feed: "new" }
  ShowHN -> href @"/:feed" { feed: "show" }
  Ask -> href @"/:feed" { feed: "ask" }
  Jobs -> href @"/:feed" { feed: "job" }

feedLabel :: Feed -> String
feedLabel = case _ of
  Top -> "HN"
  New -> "New"
  ShowHN -> "Show"
  Ask -> "Ask"
  Jobs -> "Jobs"

apiFeed :: Feed -> String
apiFeed = case _ of
  Top -> "topstories"
  New -> "newstories"
  ShowHN -> "showstories"
  Ask -> "askstories"
  Jobs -> "jobstories"
