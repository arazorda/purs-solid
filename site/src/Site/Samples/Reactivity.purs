module Site.Samples.Reactivity where

import Prelude

import Data.Tuple.Nested ((/\))
import Solid.Component as Component
import Solid.DOM.HTML as H
import Solid.Event as Event
import Solid.Reactivity (createEffect, createMemo)
import Solid.Scope (log, perform)
import Solid.Signal (createSignal, modify_)

-- region signals
stepper :: Component.Component { step :: Int }
stepper = Component.scoped \props -> do
  count /\ setCount <- createSignal 0
  label <- createMemo ((\n -> "count: " <> show n) <$> count)
  Component.setup $ createEffect count \n -> do
    perform (log ("count is now " <> show n))
  pure $ H.button { onClick: Event.handler \_ -> modify_ setCount (_ + props.step) } label
-- endregion
