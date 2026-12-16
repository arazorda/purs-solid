-- | A handler captures committed inputs once. Its write phase has no
-- | getCommitted or arbitrary Effect lift, and cannot execute a Dispatch.
module Solid.Event
  ( module Exports
  , handler
  , handle
  , lift
  , Task
  , TaskFor
  , class Owns
  , latest
  , Detached
  , logDetached
  , Policy(..)
  , createTask
  , send
  , sendDetached
  , preventDefault
  , stopPropagation
  , flush
  , modifyRef
  , perform
  , bounds
  , viewport
  ) where

import Prelude
import Solid.Internal.Diagnostics (captureCause)
import Solid.Internal.Dependency (class Dependency)

import Data.Either (Either)
import Data.Maybe (Maybe(..))
import Effect (Effect)
import Effect.Aff (launchAff_, try, runAff, killFiber, error)
import Solid.Internal.Setup (Owned(..), SetupFor)
import Effect.Console as Console
import Effect.Class (liftEffect)
import Effect.Exception (Error)
import Effect.Ref (Ref)
import Effect.Ref as Ref
import Solid.Internal.Scope (DispatchFor(..), Event, EventFor(..), Global, Load(..), Sink(..))
import Solid.Internal.Scope (Dispatch, DispatchFor, Event, EventFor) as Exports
import Solid.Reactivity as Reactivity
import Solid.Signal (Accessor, getCommitted)
import Web.DOM.Element (getBoundingClientRect)
import Web.DOM.NonElementParentNode (getElementById)
import Web.Event.Event as DOM
import Web.HTML (window)
import Web.HTML.HTMLDocument as Document
import Web.HTML.Window as Window

handler :: forall s e. (e -> EventFor s Unit) -> e -> DispatchFor s
handler respond e = case respond e of Event run -> Dispatch run

handle :: forall s a e. Accessor a -> (a -> e -> EventFor s Unit) -> e -> DispatchFor s
handle input respond e = Dispatch do
  captured <- getCommitted input
  case respond captured e of Event run -> run

-- | Lift an unscoped event action into a scoped component region.
lift :: forall s a. Event a -> EventFor s a
lift (Event run) = Event run

-- | One independent lane per createTask, closed on owner disposal.
foreign import data TaskFor :: Type -> Type

type role TaskFor nominal
type Task = TaskFor Global

class Monad m <= Owns m s | m -> s where
  createTask :: Policy -> m (TaskFor s)

instance Owns (SetupFor env) Global where
  createTask = createTaskImpl <<< policyName

instance Owns (Owned s) s where
  createTask = Owned <<< createTaskImpl <<< policyName

latest :: forall m s a. Owns m s => m (Load a -> (Either Error a -> EventFor s Unit) -> EventFor s Unit)
latest = send <$> createTask Latest

data Policy = Latest | Queue | Parallel

policyName :: Policy -> String
policyName = case _ of
  Latest -> "latest"
  Queue -> "queue"
  Parallel -> "parallel"

foreign import createTaskImpl :: forall s env. String -> SetupFor env (TaskFor s)
foreign import schedule :: forall s a. TaskFor s -> ((a -> Effect Unit) -> Effect (Effect Unit)) -> (a -> EventFor s Unit) -> EventFor s Unit

send :: forall s a. TaskFor s -> Load a -> (Either Error a -> EventFor s Unit) -> EventFor s Unit
send task (Load work) respond = do
  resume <- Event captureCause
  let
    launch finish = do
      fiber <- runAff finish work
      pure (launchAff_ (killFiber (error "Event task cancelled") fiber))
    deliver outcome = case respond outcome of Event run -> Event (resume run)
  schedule task launch deliver

-- | Detached completions have no write, DOM, task or arbitrary effect capability.
newtype Detached a = Detached (Effect a)

derive newtype instance Functor Detached
derive newtype instance Apply Detached
derive newtype instance Applicative Detached
derive newtype instance Bind Detached
derive newtype instance Monad Detached

logDetached :: String -> Detached Unit
logDetached = Detached <<< Console.log

-- | Explicit opt-in for independent work that must outlive the owner.
sendDetached :: forall s a. Dependency a => Load a -> (Either Error a -> Detached Unit) -> EventFor s Unit
sendDetached (Load work) respond = Event $ launchAff_ do
  outcome <- try work
  case respond outcome of Detached run -> liftEffect run

modifyRef :: forall s a. Dependency a => (a -> a) -> Ref a -> EventFor s a
modifyRef f = Event <<< Ref.modify f

perform :: forall s a. Sink a -> EventFor s a
perform (Sink action) = Event action

-- | Distance from the viewport top to the element with this id.
bounds :: forall s. String -> EventFor s (Maybe Number)
bounds name = Event do
  doc <- window >>= Window.document
  el <- getElementById name (Document.toNonElementParentNode doc)
  case el of
    Nothing -> pure Nothing
    Just node -> Just <<< _.top <$> getBoundingClientRect node

-- | Bottom of the viewport and document height in CSS pixels.
foreign import viewport :: forall s. EventFor s { bottom :: Number, height :: Number }

preventDefault :: forall s. DOM.Event -> EventFor s Unit
preventDefault = Event <<< DOM.preventDefault

stopPropagation :: forall s. DOM.Event -> EventFor s Unit
stopPropagation = Event <<< DOM.stopPropagation

-- | Applies pending signal/store writes immediately, before starting an action
-- | or measuring the updated DOM.
flush :: forall s. EventFor s Unit
flush = Event Reactivity.flush
