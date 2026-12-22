-- | Per-request setup that runs right before `renderToStream` in Start mode.
-- | Set `start.serverRenderSetup` to a module exporting
-- | `serverRenderSetup :: ServerRenderSetupFn`.
module Solid.Start.ServerRenderSetup
  ( ServerRenderSetup
  , ServerRenderSetupFn
  , serverRenderSetup
  ) where

import Prelude

import Control.Promise (Promise, fromAff)
import Data.Maybe (Maybe)
import Data.Nullable (Nullable, toNullable)
import Effect (Effect)
import Effect.Aff (Aff)
import Solid.JSX (JSX)
import Solid.Start.RequestEvent (RequestEvent)

-- | Runs before a page renders with the request event and the app view.
-- | Return `Just replacement` to render it inside the document in place of the
-- | app, or `Nothing` to render the app unchanged.
type ServerRenderSetup = RequestEvent -> JSX -> Aff (Maybe JSX)

foreign import data ServerRenderSetupFn :: Type

serverRenderSetup :: ServerRenderSetup -> ServerRenderSetupFn
serverRenderSetup handler = serverRenderSetupImpl \event app ->
  fromAff (toNullable <$> handler event app)

foreign import serverRenderSetupImpl :: (RequestEvent -> JSX -> Effect (Promise (Nullable JSX))) -> ServerRenderSetupFn
