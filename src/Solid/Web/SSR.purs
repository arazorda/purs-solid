-- | Server rendering. Run under Node's default export conditions, which select
-- | Solid's server build.
module Solid.Web.SSR
  ( RenderOptions
  , renderToString
  , renderToStringAsync
  , renderToStringAsyncWithHead
  , renderToReadableStream
  , hydrationScript
  , hydrationScriptElement
  , configureServerErrors
  ) where

import Prelude

import Control.Promise (Promise, toAffE)
import Data.ArrayBuffer.Types (Uint8Array)
import Data.Maybe (Maybe)
import Data.Nullable (Nullable, toNullable)
import Effect (Effect)
import Effect.Aff (Aff)
import Effect.Exception (Error)
import Effect.Uncurried (EffectFn1, EffectFn2, runEffectFn1, runEffectFn2)
import Prim.Row as Row
import Solid.JSX (JSX)
import Web.Fetch.AbortController (AbortSignal)
import Web.Streams.ReadableStream (ReadableStream)

type RenderOptions =
  ( -- | The CSP nonce for inline scripts.
    nonce :: String
  -- | Tells apart several hydrated views on one page.
  , renderId :: String
  -- | Leave out the scripts that hydration needs.
  , noScripts :: Boolean
  -- | Sees every error during the render.
  , onError :: Error -> Effect Unit
  -- | Receives head tags when the rendered HTML has no `</head>` tag.
  , onHead :: String -> Effect Unit
  -- | Stops a streaming render.
  , signal :: AbortSignal
  )

-- | Takes any subset of `RenderOptions`, as all of these do. Doesn't wait for
-- | async values. `head` has the tags from `Solid.Meta`.
renderToString
  :: forall given missing
   . Row.Union given missing RenderOptions
  => { | given }
  -> JSX
  -> Effect { html :: String, head :: String }
renderToString = runEffectFn2 renderToStringImpl

-- | Waits for all async values.
renderToStringAsync :: forall given missing. Row.Union given missing RenderOptions => { | given } -> JSX -> Aff String
renderToStringAsync options = toAffE <<< runEffectFn2 renderToStringAsyncImpl options

-- | Like `renderToStringAsync`, also returning the `Solid.Meta` head tags when
-- | the rendered HTML has no `</head>` tag.
renderToStringAsyncWithHead
  :: forall given missing
   . Row.Union given missing RenderOptions
  => { | given }
  -> JSX
  -> Aff { html :: String, head :: String }
renderToStringAsyncWithHead options = toAffE <<< runEffectFn2 renderToStringAsyncWithHeadImpl options

-- | Sends the page with its fallbacks first, then each async part.
renderToReadableStream
  :: forall given missing
   . Row.Union given missing RenderOptions
  => { | given }
  -> JSX
  -> Effect (ReadableStream Uint8Array)
renderToReadableStream = runEffectFn2 renderToReadableStreamImpl

-- | The script that records events until hydration. Put it in `<head>`.
hydrationScript :: forall given missing. Row.Union given missing (nonce :: String) => { | given } -> Effect String
hydrationScript = runEffectFn1 hydrationScriptImpl

-- | Renders Solid's `<HydrationScript />` inside a custom Start-mode document shell.
hydrationScriptElement :: forall given missing. Row.Union given missing (nonce :: String) => { | given } -> JSX
hydrationScriptElement = hydrationScriptElementImpl

-- | Registers an ambient server error hook for SSR renders and server
-- | functions. Pass `Nothing` to clear it.
configureServerErrors :: Maybe (Error -> Effect Unit) -> Effect Unit
configureServerErrors = runEffectFn1 configureServerErrorsImpl <<< toNullable

foreign import renderToStringImpl :: forall options. EffectFn2 { | options } JSX { html :: String, head :: String }
foreign import renderToStringAsyncImpl :: forall options. EffectFn2 { | options } JSX (Promise String)
foreign import renderToStringAsyncWithHeadImpl :: forall options. EffectFn2 { | options } JSX (Promise { html :: String, head :: String })
foreign import renderToReadableStreamImpl :: forall options. EffectFn2 { | options } JSX (ReadableStream Uint8Array)
foreign import hydrationScriptImpl :: forall options. EffectFn1 { | options } String
foreign import hydrationScriptElementImpl :: forall options. { | options } -> JSX
foreign import configureServerErrorsImpl :: EffectFn1 (Nullable (Error -> Effect Unit)) Unit
