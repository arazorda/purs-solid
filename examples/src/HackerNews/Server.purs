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

import Data.Argonaut.Decode (class DecodeJson, decodeJson, parseJson, printJsonDecodeError)
import Data.Array as Array
import Data.Either as Either
import Data.Either (either)
import Data.Maybe (Maybe, fromMaybe)
import Data.Traversable (traverse)
import JSURI (encodeURIComponent)
import Solid.Start.Read (Read)
import Solid.Start.Read as Read
import Solid.Refined as Refined
import Solid.Start.ServerFunction (ServerQuery, serverQuery)
import Solid.Start.UseServer (useServer)

type Story =
  { id :: Int
  , title :: String
  , url :: Maybe Refined.SafeUrl
  , points :: Int
  , by :: Maybe String
  , time :: Int
  , comments :: Int
  }

type Comment =
  { id :: Int
  , parent :: Int
  , by :: Maybe String
  , html :: String
  , time :: Int
  }

type StoryPage = { story :: Story, comments :: Array Comment }

type User = { id :: String, created :: Int, karma :: Int, about :: Maybe String }

type Item =
  { id :: Int
  , title :: Maybe String
  , url :: Maybe String
  , score :: Maybe Int
  , by :: Maybe String
  , time :: Maybe Int
  , descendants :: Maybe Int
  , kids :: Maybe (Array Int)
  , deleted :: Maybe Boolean
  , dead :: Maybe Boolean
  , text :: Maybe String
  }

pageSize :: Int
pageSize = 30

maxComments :: Int
maxComments = 200

getJson :: forall a. DecodeJson a => String -> Read a
getJson path = do
  body <- Read.getText ("https://hacker-news.firebaseio.com/v0/" <> path <> ".json")
  either (Read.fail <<< printJsonDecodeError) pure (parseJson body >>= decodeJson)

item :: Int -> Read (Maybe Item)
item id = getJson ("item/" <> show id)

live :: Item -> Boolean
live found = not (fromMaybe false found.deleted || fromMaybe false found.dead)

toStory :: Item -> Story
toStory found =
  { id: found.id
  , title: fromMaybe "" found.title
  , url: (found.url >>= Either.hush <<< Refined.safeUrl)
  , points: fromMaybe 0 found.score
  , by: found.by
  , time: fromMaybe 0 found.time
  , comments: fromMaybe 0 found.descendants
  }

replies :: Item -> Array { kid :: Int, parent :: Int }
replies found = { kid: _, parent: found.id } <$> fromMaybe [] found.kids

stories :: ServerQuery { feed :: String, page :: Int } (Array Story)
stories = serverQuery \{ feed, page } -> do
  ids <- getJson feed
  items <- Read.parallel item (Array.slice ((page - 1) * pageSize) (page * pageSize) ids)
  pure (toStory <$> Array.filter (not <<< fromMaybe false <<< _.deleted) (Array.catMaybes items))

story :: ServerQuery Int (Maybe StoryPage)
story = serverQuery \id -> item id >>= traverse \found -> do
  comments <- loadComments (replies found) []
  pure { story: toStory found, comments }
  where
  loadComments frontier loaded
    | Array.null frontier || Array.length loaded >= maxComments = pure loaded
    | otherwise = do
        let batch = Array.take (maxComments - Array.length loaded) frontier
        items <- Read.parallel (item <<< _.kid) batch
        let kept = Array.filter (live <<< _.found) (Array.catMaybes (Array.zipWith (\{ parent } -> map { parent, found: _ }) batch items))
        loadComments (kept >>= replies <<< _.found) $ loaded <> map toComment kept
  toComment { parent, found } = { id: found.id, parent, by: found.by, html: fromMaybe "" found.text, time: fromMaybe 0 found.time }

user :: ServerQuery String (Maybe User)
user = serverQuery \id -> do
  found :: Maybe { id :: String, created :: Maybe Int, karma :: Maybe Int, about :: Maybe String } <-
    getJson ("user/" <> fromMaybe id (encodeURIComponent id))
  pure $ found <#> \u ->
    { id: u.id, created: fromMaybe 0 u.created, karma: fromMaybe 0 u.karma, about: u.about }
