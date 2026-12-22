-- | A `Reply` is what a form action returns to redirect, revalidate queries or
-- | set a status. `httpStatus` and `httpHeader` set the response of a page
-- | while it renders, and do nothing in the browser.
module Solid.Start.Response
  ( module Exports
  , ReplyOptions
  , reply
  , replyWith
  , redirect
  , redirectWith
  , reload
  , reloadWith
  , httpStatus
  , httpHeader
  ) where

import Prelude

import Data.Argonaut.Core (Json)
import Data.Function.Uncurried (Fn2, runFn2)
import Effect.Uncurried (EffectFn1, EffectFn2, runEffectFn1, runEffectFn2)
import Prim.Row as Row
import Solid.Internal.Serializable (class Serializable, Reply, Server, encode)
import Solid.Internal.Serializable (Reply) as Exports
import Solid.Internal.Setup (Setup(..))
import Solid.Router.Query (QueryKey)

type ReplyOptions =
  ( status :: Int
  -- | The queries to reload. Every shown query reloads by default.
  , revalidate :: Array QueryKey
  )

reply :: forall a. Serializable Server a => a -> Reply a
reply = replyWith {}

-- | Takes any subset of `ReplyOptions`, as all of these do.
replyWith :: forall a given missing. Serializable Server a => Row.Union given missing ReplyOptions => { | given } -> a -> Reply a
replyWith options value = runFn2 replyImpl (encode @Server value) options

redirect :: forall a. String -> Reply a
redirect = redirectWith {}

redirectWith :: forall a given missing. Row.Union given missing ReplyOptions => { | given } -> String -> Reply a
redirectWith options url = runFn2 redirectImpl url options

-- | Reloads queries without a result.
reload :: forall a. Reply a
reload = reloadWith {}

reloadWith :: forall a given missing. Row.Union given missing ReplyOptions => { | given } -> Reply a
reloadWith = reloadImpl

foreign import replyImpl :: forall a options. Fn2 Json { | options } (Reply a)
foreign import redirectImpl :: forall a options. Fn2 String { | options } (Reply a)
foreign import reloadImpl :: forall a options. { | options } -> Reply a

httpStatus :: Int -> Setup Unit
httpStatus = Setup <<< runEffectFn1 httpStatusImpl

httpHeader :: String -> String -> Setup Unit
httpHeader name = Setup <<< runEffectFn2 httpHeaderImpl name

foreign import httpStatusImpl :: EffectFn1 Int Unit
foreign import httpHeaderImpl :: EffectFn2 String String Unit
