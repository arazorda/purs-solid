module Examples.HackerNews.Server
  ( module Solid.Start.UseServer
  , Story
  , Comment
  , StoryPage
  , User
  , stories
  , story
  , user
  ) where

import Prelude

import Control.Parallel (parTraverse)
import Data.Argonaut.Decode (class DecodeJson, decodeJson, parseJson, printJsonDecodeError)
import Data.Array as Array
import Data.Either (either)
import Data.Maybe (Maybe, fromMaybe)
import Data.Traversable (traverse)
import Effect.Aff (Aff, error, throwError)
import Fetch (fetch)
import JSURI (encodeURIComponent)
import Solid.DOM (TrustedHtml)
import Solid.Sanitize (sanitize)
import Solid.Start.ServerFunction (Read, ServerFunction, serverQuery)
import Solid.Start.UseServer (useServer)

type Story = { id :: Int, title :: String, url :: Maybe String, points :: Int, by :: String, comments :: Int }

type Comment = { id :: Int, parent :: Int, by :: String, html :: TrustedHtml }

type StoryPage = { story :: Story, comments :: Array Comment }

type User = { id :: String, karma :: Maybe Int, about :: TrustedHtml }

type Item =
  { id :: Int
  , title :: Maybe String
  , url :: Maybe String
  , score :: Maybe Int
  , by :: Maybe String
  , descendants :: Maybe Int
  , kids :: Maybe (Array Int)
  , deleted :: Maybe Boolean
  , dead :: Maybe Boolean
  , text :: Maybe String
  }

getJson :: forall a. DecodeJson a => String -> Aff a
getJson path = do
  body <- fetch ("https://hacker-news.firebaseio.com/v0/" <> path <> ".json") {} >>= _.text
  either (throwError <<< error <<< printJsonDecodeError) pure (parseJson body >>= decodeJson)

-- | The items that still exist.
getItems :: Array Int -> Aff (Array Item)
getItems ids = Array.filter live <<< Array.catMaybes <$> parTraverse (getJson <<< append "item/" <<< show) ids
  where
  live found = found.deleted /= pure true && found.dead /= pure true

toStory :: Item -> Story
toStory item =
  { id: item.id
  , title: fromMaybe "" item.title
  , url: item.url
  , points: fromMaybe 0 item.score
  , by: fromMaybe "anonymous" item.by
  , comments: fromMaybe 0 item.descendants
  }

stories :: ServerFunction Read { feed :: String, page :: Int } (Array Story)
stories = serverQuery \{ feed, page } -> do
  ids <- getJson $ feed <> "stories"
  map toStory <$> getItems (Array.slice ((page - 1) * 30) (page * 30) ids)

story :: ServerFunction Read Int (Maybe StoryPage)
story = serverQuery \id -> Array.head <$> getItems [ id ] >>= traverse \item ->
  { story: toStory item, comments: _ } <$> loadComments [ item ] []
  where
  -- One level of replies at a time, up to 200 comments.
  loadComments parents loaded = do
    let kids = parents >>= \parent -> { parent: parent.id, id: _ } <$> fromMaybe [] parent.kids
    case Array.take (200 - Array.length loaded) kids of
      [] -> pure loaded
      batch -> do
        items <- getItems (_.id <$> batch)
        loadComments items $ loaded <> (items >>= toComment batch)
  toComment batch item = Array.filter (\kid -> kid.id == item.id) batch <#> \{ parent } ->
    { id: item.id, parent, by: fromMaybe "anonymous" item.by, html: sanitize $ fromMaybe "" item.text }

user :: ServerFunction Read String (Maybe User)
user = serverQuery \id -> map toUser <$> getJson ("user/" <> fromMaybe "" (encodeURIComponent id))
  where
  toUser :: { id :: String, karma :: Maybe Int, about :: Maybe String } -> User
  toUser found = found { about = sanitize $ fromMaybe "" found.about }
