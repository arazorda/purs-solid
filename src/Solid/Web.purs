-- | Mounting views in the browser. Each result removes the view.
module Solid.Web
  ( isServer
  , isDev
  , isHydrating
  , onHydrationEnd
  , configureClientErrors
  , RenderOptions
  , render
  , renderWith
  , hydrate
  , hydrateWith
  , mount
  , mountAt
  , hydrateAt
  ) where

import Prelude

import Data.Maybe (Maybe, maybe)
import Data.Nullable (Nullable, toNullable)
import Effect (Effect)
import Effect.Exception (Error, throw)
import Effect.Uncurried (EffectFn1, EffectFn3, runEffectFn1, runEffectFn3)
import Prim.Row as Row
import Solid.JSX (JSX)
import Web.DOM.Element (Element)
import Web.DOM.NonElementParentNode (getElementById)
import Web.HTML (window)
import Web.HTML.HTMLDocument (body, toNonElementParentNode)
import Web.HTML.HTMLElement (toElement)
import Web.HTML.Window (document)

-- | An `Effect`, so that views can't branch on it: the server and the browser
-- | must render the same markup.
foreign import isServer :: Effect Boolean

-- | `true` in Solid's development build.
foreign import isDev :: Effect Boolean

-- | `true` while claiming server-rendered DOM during hydration.
foreign import isHydrating :: Effect Boolean

-- | Runs once after hydration finishes (or in the next microtask if not hydrating).
onHydrationEnd :: Effect Unit -> Effect Unit
onHydrationEnd = runEffectFn1 onHydrationEndImpl

-- | Registers an ambient client error hook for errors caught by `errored`
-- | boundaries. Pass `Nothing` to clear it.
configureClientErrors :: Maybe (Error -> Effect Unit) -> Effect Unit
configureClientErrors = runEffectFn1 configureClientErrorsImpl <<< toNullable

foreign import onHydrationEndImpl :: EffectFn1 (Effect Unit) Unit
foreign import configureClientErrorsImpl :: EffectFn1 (Nullable (Error -> Effect Unit)) Unit

type RenderOptions =
  ( -- | Sees the errors that an `errored` handles.
    onError :: Error -> Effect Unit
  -- | Tells apart several hydrated views on one page.
  , renderId :: String
  )

-- | Appends the view to the element's children.
render :: JSX -> Element -> Effect (Effect Unit)
render = renderWith {}

-- | Takes any subset of `RenderOptions`.
renderWith :: forall given missing. Row.Union given missing RenderOptions => { | given } -> JSX -> Element -> Effect (Effect Unit)
renderWith = runEffectFn3 renderImpl

-- | Attaches the view to the server-rendered content of the element.
hydrate :: JSX -> Element -> Effect (Effect Unit)
hydrate = hydrateWith {}

-- | Takes any subset of `RenderOptions`.
hydrateWith :: forall given missing. Row.Union given missing RenderOptions => { | given } -> JSX -> Element -> Effect (Effect Unit)
hydrateWith = runEffectFn3 hydrateImpl

foreign import renderImpl :: forall options. EffectFn3 { | options } JSX Element (Effect Unit)
foreign import hydrateImpl :: forall options. EffectFn3 { | options } JSX Element (Effect Unit)

-- | Renders into `document.body`, for an app's `main`.
mount :: JSX -> Effect Unit
mount view = window >>= document >>= body >>= maybe (throw "purs-solid: no document.body") (void <<< render view <<< toElement)

-- | Renders into the element with this id.
mountAt :: String -> JSX -> Effect Unit
mountAt id = atElement id <<< render

-- | Hydrates the element with this id.
hydrateAt :: String -> JSX -> Effect Unit
hydrateAt id = atElement id <<< hydrate

atElement :: String -> (Element -> Effect (Effect Unit)) -> Effect Unit
atElement id run = window >>= document >>= toNonElementParentNode >>> getElementById id >>=
  maybe (throw ("purs-solid: no element with id " <> show id)) (void <<< run)
