-- | Browser-only setup and automatically released subscriptions.
module Solid.Browser (windowWidth, onResize) where

import Prelude
import Effect (Effect)
import Solid.Internal.Scope (EventFor(..), Sink(..))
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
