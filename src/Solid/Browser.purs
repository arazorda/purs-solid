-- | Browser-only setup and automatically released subscriptions.
module Solid.Browser (windowWidth, onResize, onHashChange, onAnimationFrame, idle, now, random) where

import Prelude

import Control.Monad.Reader.Trans (ReaderT(..))
import Data.Either (Either(..))
import Effect (Effect)
import Effect.Aff (effectCanceler, makeAff)
import Solid.Internal.Scope (EventFor(..), Load(..), Managed(..), Sink(..))
import Solid.Internal.Setup (SetupFor(..))
import Solid.Internal.View (Browser)
import Solid.Scope (SettledFor, listen, perform)
import Web.Event.Event (EventType(..))
import Web.HTML (window)
import Web.HTML.Window as Window

windowWidth :: SetupFor Browser Int
windowWidth = Setup (window >>= Window.innerWidth)

type Size = { width :: Int, height :: Int }

size :: Effect Size
size = do
  win <- window
  width <- Window.innerWidth win
  height <- Window.innerHeight win
  pure { width, height }

onResize :: forall s. (Size -> EventFor s Unit) -> SettledFor s Unit
onResize respond = do
  target <- perform (Sink (Window.toEventTarget <$> window))
  let sample = size >>= \value -> case respond value of Event run -> run
  listen target (EventType "resize") (const (Event sample))
  perform (Sink sample)

-- | Mirrors `window.location.hash` on mount and on every `hashchange` event,
-- | removing the listener automatically on owner disposal.
onHashChange :: forall s. (String -> EventFor s Unit) -> SettledFor s Unit
onHashChange callback = Managed $ ReaderT \register ->
  onHashChangeImpl (\hash -> case callback hash of Event run -> run) >>= register

-- | Runs `callback` on each animation frame with the frame timestamp (ms),
-- | cancelling automatically on owner disposal.
onAnimationFrame :: forall s. (Number -> EventFor s Unit) -> SettledFor s Unit
onAnimationFrame callback = Managed $ ReaderT \register ->
  onAnimationFrameImpl (\ts -> case callback ts of Event run -> run) >>= register

-- | Suspends a `Load` until the browser is idle (`requestIdleCallback`, falling
-- | back to `setTimeout`), cancelling cleanly if the load is superseded.
idle :: Load Unit
idle = Load $ makeAff \done ->
  effectCanceler <$> idleImpl (done (Right unit))

-- | Monotonic high-resolution timestamp in milliseconds (`performance.now()`).
now :: Sink Number
now = Sink nowImpl

-- | Uniform pseudo-random number in `[0, 1)` (`Math.random()`).
random :: Sink Number
random = Sink randomImpl

foreign import nowImpl :: Effect Number
foreign import randomImpl :: Effect Number
foreign import onHashChangeImpl :: (String -> Effect Unit) -> Effect (Effect Unit)
foreign import onAnimationFrameImpl :: (Number -> Effect Unit) -> Effect (Effect Unit)
foreign import idleImpl :: Effect Unit -> Effect (Effect Unit)
