module Site.Samples.Async where

import Prelude

import Data.Tuple.Nested ((/\))
import Solid.Async (Load, createAsync, refresh)
import Solid.Component as Component
import Solid.Control as Control
import Solid.DOM.HTML as H
import Solid.Event as Event
import Solid.Signal (Accessor)

fetchUser :: Int -> Load { name :: String }
fetchUser id = pure { name: "User " <> show id }

-- region async
user :: Component.Component { id :: Accessor Int }
user = Component.component \props -> do
  found /\ reload <- createAsync (fetchUser <$> props.id)
  pure $ Control.await (H.p {} "Loading…") found \userData ->
    H.div {}
      [ H.h2 {} (_.name <$> userData)
      , H.button { onClick: Event.handler \_ -> refresh reload } "Reload"
      ]
-- endregion
