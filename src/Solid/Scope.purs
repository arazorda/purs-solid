-- | Operations permitted inside untracked effects and resource cleanup.
module Solid.Scope
  ( module Exports
  , log
  , listen
  , writeRef
  , modifyRef
  , cleanupRef
  , select
  , setAttribute
  , setTitle
  ) where

import Prelude

import Effect (Effect)
import Effect.Console as Console
import Effect.Ref (Ref)
import Effect.Ref as Ref
import Solid.Internal.Scope (Sink(..), Cleanup(..))
import Solid.Internal.Scope (Sink, Cleanup, class CanWrite) as Exports
import Web.DOM.Element (Element)
import Web.DOM.Element as Element
import Web.Event.Event (Event, EventType)
import Web.Event.EventTarget (EventTarget, addEventListener, eventListener, removeEventListener)
import Web.HTML as HTML
import Web.HTML.HTMLDocument as Document
import Web.HTML.HTMLInputElement (HTMLInputElement)
import Web.HTML.HTMLInputElement as Input
import Web.HTML.Window as Window

log :: String -> Sink Unit
log = Sink <<< Console.log

writeRef :: forall a. a -> Ref a -> Sink Unit
writeRef value = Sink <<< Ref.write value

modifyRef :: forall a. (a -> a) -> Ref a -> Sink Unit
modifyRef update = Sink <<< Ref.modify_ update

cleanupRef :: forall a. (a -> a) -> Ref a -> Cleanup Unit
cleanupRef update = Cleanup <<< Ref.modify_ update

select :: HTMLInputElement -> Sink Unit
select = Sink <<< Input.select

setAttribute :: String -> String -> Element -> Sink Unit
setAttribute name value = Sink <<< Element.setAttribute name value

setTitle :: String -> Sink Unit
setTitle title = Sink (HTML.window >>= Window.document >>= Document.setTitle title)

-- | An effect may install a listener, with writes allowed only on dispatch.
-- | Returning this cleanup from createEffect removes it on rerun and disposal.
listen :: EventTarget -> EventType -> (Event -> Effect Unit) -> Sink (Cleanup Unit)
listen target name callback = Sink do
  listener <- eventListener callback
  addEventListener name listener false target
  pure (Cleanup (removeEventListener name listener false target))
