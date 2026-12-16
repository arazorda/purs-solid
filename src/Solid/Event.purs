-- | A handler captures committed inputs once. Its write phase has no
-- | getCommitted or arbitrary Effect lift, and cannot execute a Dispatch.
module Solid.Event
  ( module Exports
  , handler
  , handle
  , Task
  , Policy(..)
  , createTask
  , send
  , sendDetached
  , preventDefault
  , stopPropagation
  , modifyRef
  , perform
  , bounds
  , viewport
  ) where

import Prelude
import Solid.Internal.Dependency (class Dependency)

import Data.Either (Either)
import Data.Maybe (Maybe(..))
import Effect (Effect)
import Effect.Aff (launchAff_, try, runAff, killFiber, error)
import Solid.Internal.Setup (Setup)
import Effect.Class (liftEffect)
import Effect.Exception (Error)
import Effect.Ref (Ref)
import Effect.Ref as Ref
import Solid.Internal.Scope (Dispatch(..), Event(..), Load(..), Sink(..))
import Solid.Internal.Scope (Dispatch, Event) as Exports
import Solid.Signal (Accessor, getCommitted)
import Web.DOM.Element (getBoundingClientRect)
import Web.DOM.NonElementParentNode (getElementById)
import Web.Event.Event as DOM
import Web.HTML (window)
import Web.HTML.HTMLDocument as Document
import Web.HTML.Window as Window

handler :: forall e. (e -> Event Unit) -> e -> Dispatch
handler respond e = case respond e of Event run -> Dispatch run

handle :: forall a e. Accessor a -> (a -> e -> Event Unit) -> e -> Dispatch
handle input respond e = Dispatch do
  captured <- getCommitted input
  case respond captured e of Event run -> run

-- | One independent lane per createTask, closed on owner disposal.
foreign import data Task :: Type

data Policy = Latest | Queue | Parallel

createTask :: Policy -> Setup Task
createTask = case _ of
  Latest -> createTaskImpl "latest"
  Queue -> createTaskImpl "queue"
  Parallel -> createTaskImpl "parallel"

foreign import createTaskImpl :: String -> Setup Task
foreign import schedule :: forall a. Task -> ((a -> Effect Unit) -> Effect (Effect Unit)) -> (a -> Event Unit) -> Event Unit

send :: forall a. Task -> Load a -> (Either Error a -> Event Unit) -> Event Unit
send task (Load work) = schedule task \finish -> do
  fiber <- runAff finish work
  pure (launchAff_ (killFiber (error "Event task cancelled") fiber))

-- | Explicit opt-in for independent work that must outlive the owner.
sendDetached :: forall a. Load a -> (Either Error a -> Event Unit) -> Event Unit
sendDetached (Load work) respond = Event $ launchAff_ do
  outcome <- try work
  case respond outcome of Event run -> liftEffect run

modifyRef :: forall a. Dependency a => (a -> a) -> Ref a -> Event a
modifyRef f = Event <<< Ref.modify f

perform :: forall a. Sink a -> Event a
perform (Sink action) = Event action

-- | Distance from the viewport top to the element with this id.
bounds :: String -> Event (Maybe Number)
bounds name = Event do
  doc <- window >>= Window.document
  el <- getElementById name (Document.toNonElementParentNode doc)
  case el of
    Nothing -> pure Nothing
    Just node -> Just <<< _.top <$> getBoundingClientRect node

-- | Bottom of the viewport and document height in CSS pixels.
foreign import viewport :: Event { bottom :: Number, height :: Number }

preventDefault :: DOM.Event -> Event Unit
preventDefault = Event <<< DOM.preventDefault

stopPropagation :: DOM.Event -> Event Unit
stopPropagation = Event <<< DOM.stopPropagation
