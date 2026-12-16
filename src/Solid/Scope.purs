-- | Operations permitted inside untracked effects and resource cleanup.
module Solid.Scope
  ( module Exports
  , log
  , Managed
  , Settled
  , SettledFor
  , liftSettled
  , perform
  , release
  , onScroll
  , interval
  , timeout
  , abortSignal
  , subscribe
  , observeSize
  , listen
  , readRef
  , writeRef
  , modifyRef
  , cleanupRef
  , select
  , setDataAttribute
  , setTitle
  ) where

import Prelude
import Solid.Internal.Dependency (class Dependency)

import Control.Monad.Reader.Trans (ReaderT(..))
import Data.Either (Either)
import Effect (Effect)
import Effect.Aff (delay, Milliseconds(..), launchAff, launchAff_, killFiber, error, try)
import Effect.Class (liftEffect)
import Effect.Console as Console
import Effect.Exception (Error)
import Effect.Ref (Ref)
import Effect.Ref as Ref
import Solid.Internal.Scope (Sink(..), Cleanup(..), Applying, Mounted, EventFor(..))
import Solid.Internal.Scope as Internal
import Solid.Internal.Scope (Sink, Cleanup, class CanWrite) as Exports
import Web.DOM.Element (Element)
import Web.DOM.Element as Element
import Web.Event.Event (EventType(..))
import Web.Event.Event as DOM
import Web.Event.EventTarget (EventTarget, addEventListener, eventListener, removeEventListener)
import Web.Fetch.AbortController as Abort
import Web.HTML as HTML
import Web.HTML.HTMLDocument as Document
import Web.HTML.HTMLInputElement (HTMLInputElement)
import Web.HTML.HTMLInputElement as Input
import Web.HTML.Window as Window

log :: String -> Sink Unit
log = Sink <<< Console.log

readRef :: forall a. Dependency a => Ref a -> Sink a
readRef = Sink <<< Ref.read

writeRef :: forall a. Dependency a => a -> Ref a -> Sink Unit
writeRef value = Sink <<< Ref.write value

modifyRef :: forall a. Dependency a => (a -> a) -> Ref a -> Sink Unit
modifyRef update = Sink <<< Ref.modify_ update

cleanupRef :: forall a. Dependency a => (a -> a) -> Ref a -> Cleanup Unit
cleanupRef update = Cleanup <<< Ref.modify_ update

select :: HTMLInputElement -> Sink Unit
select = Sink <<< Input.select

setDataAttribute :: String -> String -> Element -> Sink Unit
setDataAttribute name value = Sink <<< Element.setAttribute ("data-" <> name) value

setTitle :: String -> Sink Unit
setTitle title = Sink (HTML.window >>= Window.document >>= Document.setTitle title)

type Managed = Internal.Managed Applying
type Settled = SettledFor Internal.Global
type SettledFor s = Internal.Managed (Mounted s)

-- | Lift an unscoped settled subscription into a scoped component region.
liftSettled :: forall s a. Settled a -> SettledFor s a
liftSettled (Internal.Managed run) = Internal.Managed run

perform :: forall phase a. Sink a -> Internal.Managed phase a
perform (Sink action) = Internal.Managed (ReaderT (const action))

release :: forall phase. Cleanup Unit -> Internal.Managed phase Unit
release (Cleanup cleanup) = Internal.Managed (ReaderT \register -> register cleanup)

acquire :: forall phase. Effect (Effect Unit) -> Internal.Managed phase Unit
acquire install = Internal.Managed (ReaderT \register -> install >>= register)

listen :: forall s. EventTarget -> EventType -> (DOM.Event -> EventFor s Unit) -> SettledFor s Unit
listen target name callback = acquire do
  listener <- eventListener (\event -> case callback event of Event run -> run)
  addEventListener name listener false target
  pure (removeEventListener name listener false target)

interval :: forall s. Int -> EventFor s Unit -> SettledFor s Unit
interval ms (Event tick) = acquire (timerImpl true ms tick)

timeout :: forall s. Int -> EventFor s Unit -> SettledFor s Unit
timeout ms (Event tick) = acquire (timerImpl false ms tick)

observeSize :: forall s. Element -> ({ width :: Number, height :: Number } -> EventFor s Unit) -> SettledFor s Unit
observeSize element callback = acquire (observeImpl element callback)

foreign import timerImpl :: Boolean -> Int -> Effect Unit -> Effect (Effect Unit)
foreign import observeImpl :: forall s. Element -> ({ width :: Number, height :: Number } -> EventFor s Unit) -> Effect (Effect Unit)

-- | Sample on mount and on subsequent scroll events.
onScroll :: forall s. EventFor s Unit -> SettledFor s Unit
onScroll action@(Event run) = do
  target <- perform (Sink (Window.toEventTarget <$> HTML.window))
  listen target (EventType "scroll") (const action)
  perform (Sink run)

abortSignal :: forall phase. Internal.Managed phase Abort.AbortSignal
abortSignal = Internal.Managed $ ReaderT \register -> do
  controller <- Abort.new
  register (Abort.abort controller)
  pure (Abort.signal controller)

-- | Tie a cancellable load to this installation. A stale completion cannot
-- | dispatch after release, even while its asynchronous canceler is running.
subscribe :: forall s a. Internal.Load a -> (Either Error a -> EventFor s Unit) -> SettledFor s Unit
subscribe (Internal.Load work) respond = acquire do
  live <- Ref.new true
  fiber <- launchAff do
    -- Give the mount time to register teardown even for a synchronous load.
    delay (Milliseconds 0.0)
    outcome <- try work
    liftEffect do
      active <- Ref.read live
      when active case respond outcome of Event run -> run
  pure do
    Ref.write false live
    launchAff_ (killFiber (error "Subscription disposed") fiber)
