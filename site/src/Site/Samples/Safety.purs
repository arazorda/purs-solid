module Site.Samples.Safety where

import Prelude

import Data.Generic.Rep (class Generic)
import Data.Maybe (Maybe)
import Data.Tuple.Nested ((/\))
import Effect.Aff (Aff)
import Solid.Codec as Codec
import Solid.Component as Component
import Solid.DOM.HTML as H
import Solid.Event as Event
import Solid.Owned as Owned
import Solid.Refined as Refined
import Solid.Root as Root
import Solid.Scope as Scope

-- region safety-owned
clock :: Component.Component {}
clock = Component.scoped \_ -> do
  seconds <- Owned.signal 0
  Owned.onSettled (Scope.interval 1000 (seconds.modify (_ + 1)))
  pure $ H.button { onClick: Event.handler \_ -> seconds.set 0 }
    (show <$> seconds.value)

-- endregion

-- region safety-root
detached :: Aff Int
detached = Root.withRoot do
  input /\ writer <- Root.signal 1
  doubled <- Root.memo ((_ * 2) <$> input)
  Root.write writer 3
  Root.flush
  -- no: returning doubled or writer fails to type-check
  Root.read doubled

-- endregion

-- region safety-codec
data Order
data Status = Pending | Paid Int

derive instance Generic Status _

type OrderRow =
  { id :: Refined.Id Order
  , amount :: Refined.FiniteNumber
  , note :: Maybe (Maybe String)
  }

orderCodec :: Codec.Codec OrderRow
orderCodec = Codec.derived

statusCodec :: Codec.Codec Status
statusCodec = Codec.derivedGeneric

versionedStatus :: Codec.Codec Status
versionedStatus = Codec.versioned @"2" statusCodec
-- endregion
