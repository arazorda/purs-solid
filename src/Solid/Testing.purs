-- | Helpers for testing views in a DOM (a browser, or happy-dom / jsdom).
-- | Diagnostics need Solid's dev build (the `development` export condition).
module Solid.Testing
  ( settle
  , Mounted
  , mount
  , mountUsing
  , html
  , query
  , click
  , inputText
  , module Diagnostics
  ) where

import Prelude

import Data.Either (Either, either)
import Data.Foldable (for_)
import Data.Maybe (Maybe(..), maybe)
import Effect (Effect)
import Effect.Aff (Aff, Milliseconds(..), catchError, delay, throwError)
import Effect.Class (liftEffect)
import Effect.Exception (Error, throw)
import Solid.Internal.Diagnostics (Diagnostic, collectDiagnostics, ignoreDiagnostic) as Diagnostics
import Solid.Internal.View (JSX)
import Solid.Reactivity (flush)
import Solid.Web as Web
import Web.DOM.ChildNode (remove)
import Web.DOM.Document (createElement)
import Web.DOM.Element (Element, toChildNode, toEventTarget, toNode, toParentNode)
import Web.DOM.Node (appendChild)
import Web.DOM.ParentNode (QuerySelector(..), querySelector)
import Web.Event.Event (Event)
import Web.Event.EventTarget (dispatchEvent)
import Web.HTML (window)
import Web.HTML.HTMLDocument as HTMLDocument
import Web.HTML.HTMLElement as HTMLElement
import Web.HTML.HTMLInputElement as HTMLInputElement
import Web.HTML.HTMLTextAreaElement as HTMLTextAreaElement
import Web.HTML.Window (document)

-- | Applies pending writes, lets queued work run, and applies what it wrote.
settle :: Aff Unit
settle = do
  liftEffect flush
  delay (Milliseconds 0.0)
  liftEffect flush

type Mounted = { root :: Element, dispose :: Effect Unit }

-- | Renders into a fresh container appended to `document.body`. `dispose`
-- | unmounts it and removes the container.
mount :: JSX -> Aff Mounted
mount = mountUsing Web.render

-- | `mount` with another render function, e.g. `Solid.Web.renderWith options`.
mountUsing :: (JSX -> Element -> Effect (Either Error (Effect Unit))) -> JSX -> Aff Mounted
mountUsing render view = do
  container <- liftEffect do
    doc <- document =<< window
    container <- createElement "div" (HTMLDocument.toDocument doc)
    body <- HTMLDocument.body doc
    for_ body \b -> appendChild (toNode container) (HTMLElement.toNode b)
    pure container
  let cleanupContainer = liftEffect (remove (toChildNode container))
  dispose <- liftEffect (render view container) >>= either (\err -> cleanupContainer *> throwError err) pure
  let fullDispose = dispose *> remove (toChildNode container)
  catchError settle (\err -> liftEffect fullDispose *> throwError err)
  pure { root: container, dispose: fullDispose }

-- | The container's HTML once settled.
html :: Mounted -> Aff String
html mounted = settle *> liftEffect (innerHTML mounted.root)

foreign import innerHTML :: Element -> Effect String

query :: String -> Mounted -> Aff (Maybe Element)
query selector mounted = liftEffect (querySelector (QuerySelector selector) (toParentNode mounted.root))

click :: Element -> Effect Unit
click element = maybe (throw "not an HTML element") HTMLElement.click (HTMLElement.fromElement element)

-- | Sets an input or textarea's value and dispatches an `input` event.
inputText :: String -> Element -> Effect Unit
inputText value element = case HTMLInputElement.fromElement element of
  Just input -> do
    HTMLInputElement.setValue value input
    event <- inputEvent
    void (dispatchEvent event (toEventTarget element))
  Nothing -> case HTMLTextAreaElement.fromElement element of
    Just textarea -> do
      HTMLTextAreaElement.setValue value textarea
      event <- inputEvent
      void (dispatchEvent event (toEventTarget element))
    Nothing -> throw "not an input or textarea"

foreign import inputEvent :: Effect Event
