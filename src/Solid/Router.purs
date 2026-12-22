-- | Routes are matched by a path that is parsed at compile time, so a page
-- | gets exactly the params that its path declares. Link with plain anchors
-- | and `href`: `H.a { href: href @"/users/:id" { id } } "Profile"`.
module Solid.Router
  ( module Exports
  , Route
  , route
  , PreloadIntent(..)
  , PreloadArgs
  , RouteOptions
  , routeWith
  , layout
  , layoutWith
  , Router
  , RouterOptions
  , LinkPreload
  , IntentPreloadOptions
  , intentPreload
  , TapPreloadOptions
  , tapPreload
  , ViewportPreloadOptions
  , viewportPreload
  , EagerPreloadOptions
  , eagerPreload
  , LinksPlugin
  , pendingLinks
  , createRouter
  , routerView
  , routerViewAt
  , History
  , browserHistory
  , hashHistory
  , memoryHistory
  , Location
  , useLocation
  , useInRouter
  , useSearchParam
  , useSearchParamWith
  , useSearchParamAll
  , useSearchParams
  , useSearchParamsWith
  , useMatch
  , useIsRouting
  , LinkState
  , useLinkState
  , useLinkStateWith
  , NavigateOptions
  , useNavigate
  , useNavigateWith
  , useNavigateGo
  , usePreloadRoute
  , BeforeLeave
  , useBeforeLeave
  ) where

import Prelude

import Data.Maybe (Maybe)
import Data.Nullable (Nullable, notNull, null, toMaybe, toNullable)
import Data.Symbol (class IsSymbol, reflectSymbol)
import Data.Tuple.Nested (type (/\), (/\))
import Effect (Effect)
import Effect.Uncurried (EffectFn1, EffectFn2, runEffectFn1, runEffectFn2)
import Foreign.Object (Object)
import Prim.Row as Row
import Solid.Internal.Setup (class MonadReactive, Setup(..), liftReactive)
import Solid.JSX (JSX)
import Solid.Router.Path (class PathParams, RoutePattern, routePattern)
import Solid.Router.Path (class PathParams, href) as Exports
import Solid.Signal (Accessor)
import Type.Proxy (Proxy(..))

foreign import data Route :: Type

-- | Why a route's preload function was invoked.
data PreloadIntent = Initial | Native | Navigate | Preload

derive instance Eq PreloadIntent

parseIntent :: String -> PreloadIntent
parseIntent = case _ of
  "initial" -> Initial
  "native" -> Native
  "preload" -> Preload
  _ -> Navigate

type PreloadArgs params =
  { params :: Record params
  , location :: Location
  , intent :: PreloadIntent
  }

-- | `route @"/users/:id" \params -> ...`.
route :: forall @path params. IsSymbol path => PathParams path params => (Accessor (Record params) -> JSX) -> Route
route = routeWith @path {}

type RouteOptions params =
  ( -- | Runs before the route renders, and when a link to it is preloaded: start
    -- | loading its data here with `Solid.Router.Query.prefetch`.
    preload :: Record params -> Effect Unit
  -- | Like `preload`, also receiving `location` and `intent`.
  , preloadWith :: PreloadArgs params -> Effect Unit
  )

-- | Takes any subset of `RouteOptions`.
routeWith
  :: forall @path params given missing
   . IsSymbol path
  => PathParams path params
  => Row.Union given missing (RouteOptions params)
  => { | given }
  -> (Accessor (Record params) -> JSX)
  -> Route
routeWith options render = routeImpl fromNullable parseIntent (toPattern @path) options (\params _ -> render params) []

-- | Wraps the matched child route, whose path is relative to this one.
layout
  :: forall @path params
   . IsSymbol path
  => PathParams path params
  => (Accessor (Record params) -> JSX -> JSX)
  -> Array Route
  -> Route
layout = layoutWith @path {}

-- | Like `layout`, taking any subset of `RouteOptions`.
layoutWith
  :: forall @path params given missing
   . IsSymbol path
  => PathParams path params
  => Row.Union given missing (RouteOptions params)
  => { | given }
  -> (Accessor (Record params) -> JSX -> JSX)
  -> Array Route
  -> Route
layoutWith options = routeImpl fromNullable parseIntent (toPattern @path) options

toPattern :: forall @path. IsSymbol path => RoutePattern
toPattern = routePattern (reflectSymbol (Proxy @path))

type FromNullable = forall a. Nullable a -> Maybe a

fromNullable :: FromNullable
fromNullable = toMaybe

foreign import routeImpl
  :: forall params options
   . FromNullable
  -> (String -> PreloadIntent)
  -> RoutePattern
  -> { | options }
  -> (Accessor (Record params) -> JSX -> JSX)
  -> Array Route
  -> Route

foreign import data Router :: Type

-- | A strategy for preloading a link's route code and data ahead of a click.
foreign import data LinkPreload :: Type

type IntentPreloadOptions =
  ( delay :: Int
  , data :: Boolean
  )

-- | Preload a link on hover (after `delay` ms), focus, or touchstart.
intentPreload :: forall given missing. Row.Union given missing IntentPreloadOptions => { | given } -> LinkPreload
intentPreload = intentPreloadImpl

type TapPreloadOptions =
  ( data :: Boolean
  )

-- | Preload a link on `pointerdown`, ahead of its click.
tapPreload :: forall given missing. Row.Union given missing TapPreloadOptions => { | given } -> LinkPreload
tapPreload = tapPreloadImpl

type ViewportPreloadOptions =
  ( all :: Boolean
  , data :: Boolean
  , delay :: Int
  , rootMargin :: String
  )

-- | Preload links with `preload="viewport"` (or all links when `all: true`)
-- | once they stay in the viewport.
viewportPreload :: forall given missing. Row.Union given missing ViewportPreloadOptions => { | given } -> LinkPreload
viewportPreload = viewportPreloadImpl

type EagerPreloadOptions =
  ( all :: Boolean
  , data :: Boolean
  )

-- | Preload links with `preload="eager"` (or all links when `all: true`)
-- | once the page is idle.
eagerPreload :: forall given missing. Row.Union given missing EagerPreloadOptions => { | given } -> LinkPreload
eagerPreload = eagerPreloadImpl

foreign import intentPreloadImpl :: forall options. { | options } -> LinkPreload
foreign import tapPreloadImpl :: forall options. { | options } -> LinkPreload
foreign import viewportPreloadImpl :: forall options. { | options } -> LinkPreload
foreign import eagerPreloadImpl :: forall options. { | options } -> LinkPreload

foreign import data LinksPlugin :: Type

-- | Marks links covering the in-flight navigation target with `data-pending`.
foreign import pendingLinks :: LinksPlugin

type RouterOptions =
  ( -- | A path prefix for all routes.
    base :: String
  -- | `browserHistory` by default.
  , history :: History
  -- | Runs once per page load or request.
  , preload :: Effect Unit
  -- | Link preload strategies, e.g. `[ intentPreload {} ]`.
  , preloadLinks :: Array LinkPreload
  -- | Link claims plugin, e.g. `pendingLinks`.
  , links :: LinksPlugin
  , scrollRestoration :: Boolean
  , singleFlight :: Boolean
  , explicitLinks :: Boolean
  )

-- | Takes `routes` and any subset of `RouterOptions`.
createRouter
  :: forall m given missing
   . MonadReactive m
  => Row.Union given missing RouterOptions
  => { routes :: Array Route | given }
  -> m Router
createRouter options = liftReactive (runEffectFn1 createRouterImpl options)

foreign import createRouterImpl :: forall options. EffectFn1 { | options } Router

-- | `root` wraps the matched route.
routerView :: Router -> (JSX -> JSX) -> JSX
routerView = routerViewImpl null

-- | `routerView` at a fixed URL, for rendering outside of a request.
routerViewAt :: String -> Router -> (JSX -> JSX) -> JSX
routerViewAt = routerViewImpl <<< notNull

foreign import routerViewImpl :: Nullable String -> Router -> (JSX -> JSX) -> JSX

foreign import data History :: Type

foreign import browserHistory :: Effect History
foreign import hashHistory :: Effect History

-- | Starts at this URL.
foreign import memoryHistory :: String -> Effect History

type Location = { pathname :: Accessor String, search :: Accessor String, hash :: Accessor String }

useLocation :: Setup Location
useLocation = Setup useLocationImpl

foreign import useLocationImpl :: Effect Location

-- | `true` when rendered inside a `routerView`.
useInRouter :: Setup Boolean
useInRouter = Setup useInRouterImpl

foreign import useInRouterImpl :: Effect Boolean

-- | The first value of a query param. Writing `Nothing` removes it.
useSearchParam :: String -> Setup (Accessor (Maybe String) /\ (Maybe String -> Effect Unit))
useSearchParam = useSearchParamWith {}

-- | Like `useSearchParam`, passing `NavigateOptions` (such as `{ replace: true }`)
-- | when updating the query param.
useSearchParamWith
  :: forall given missing
   . Row.Union given missing NavigateOptions
  => { | given }
  -> String
  -> Setup (Accessor (Maybe String) /\ (Maybe String -> Effect Unit))
useSearchParamWith options name = Setup do
  param <- runEffectFn2 useSearchParamImpl options name
  pure ((toMaybe <$> param.get) /\ (runEffectFn1 param.set <<< toNullable))

-- | All values of a repeated query param (e.g. `?tag=a&tag=b`).
useSearchParamAll :: String -> Setup (Accessor (Array String))
useSearchParamAll name = Setup (runEffectFn1 useSearchParamAllImpl name)

-- | Reads all query params (first value per key) and updates multiple params
-- | atomically (`Nothing` removes a key).
useSearchParams :: Setup (Accessor (Object String) /\ (Object (Maybe String) -> Effect Unit))
useSearchParams = useSearchParamsWith {}

-- | Like `useSearchParams`, passing `NavigateOptions` on updates.
useSearchParamsWith
  :: forall given missing
   . Row.Union given missing NavigateOptions
  => { | given }
  -> Setup (Accessor (Object String) /\ (Object (Maybe String) -> Effect Unit))
useSearchParamsWith options = Setup do
  parts <- runEffectFn1 useSearchParamsImpl options
  pure (parts.get /\ (runEffectFn1 parts.set <<< map toNullable))

foreign import useSearchParamImpl
  :: forall options. EffectFn2 { | options } String { get :: Accessor (Nullable String), set :: EffectFn1 (Nullable String) Unit }

foreign import useSearchParamAllImpl :: EffectFn1 String (Accessor (Array String))

foreign import useSearchParamsImpl
  :: forall options. EffectFn1 { | options } { get :: Accessor (Object String), set :: EffectFn1 (Object (Nullable String)) Unit }

-- | The params of `path` while the location matches it.
useMatch :: forall @path params. IsSymbol path => PathParams path params => Setup (Accessor (Maybe (Record params)))
useMatch = Setup (map toMaybe <$> runEffectFn2 useMatchImpl fromNullable (toPattern @path))

foreign import useMatchImpl :: forall params. EffectFn2 FromNullable RoutePattern (Accessor (Nullable (Record params)))

-- | `true` while a navigation is loading the next route.
useIsRouting :: Setup (Accessor Boolean)
useIsRouting = Setup useIsRoutingImpl

foreign import useIsRoutingImpl :: Effect (Accessor Boolean)

type LinkState =
  { active :: Accessor Boolean
  , current :: Accessor Boolean
  , pending :: Accessor Boolean
  }

-- | Reactive active/current/pending state for a custom link component.
useLinkState :: Accessor String -> Setup LinkState
useLinkState = useLinkStateWith {}

-- | Pass `{ end: true }` to match only the exact pathname for `active`.
useLinkStateWith
  :: forall given missing
   . Row.Union given missing (end :: Boolean)
  => { | given }
  -> Accessor String
  -> Setup LinkState
useLinkStateWith options target = Setup (runEffectFn2 useLinkStateImpl options target)

foreign import useLinkStateImpl :: forall options. EffectFn2 { | options } (Accessor String) LinkState

type NavigateOptions =
  ( resolve :: Boolean
  , replace :: Boolean
  , scroll :: Boolean
  )

useNavigate :: Setup (String -> Effect Unit)
useNavigate = useNavigateWith {}

-- | Takes any subset of `NavigateOptions`.
useNavigateWith :: forall given missing. Row.Union given missing NavigateOptions => { | given } -> Setup (String -> Effect Unit)
useNavigateWith = Setup <<< runEffectFn1 useNavigateImpl

-- | Moves through browser history by a relative delta (e.g. `-1` to go back).
useNavigateGo :: Setup (Int -> Effect Unit)
useNavigateGo = Setup useNavigateGoImpl

foreign import useNavigateImpl :: forall options. EffectFn1 { | options } (String -> Effect Unit)
foreign import useNavigateGoImpl :: Effect (Int -> Effect Unit)

-- | Warms the routes matched by a URL (and runs their `preload` functions when
-- | `preloadData: true`).
usePreloadRoute :: Setup (String -> { preloadData :: Boolean } -> Effect Unit)
usePreloadRoute = Setup usePreloadRouteImpl

foreign import usePreloadRouteImpl :: Effect (String -> { preloadData :: Boolean } -> Effect Unit)

-- | `retry` leaves after all, without asking again.
type BeforeLeave = { to :: String, preventDefault :: Effect Unit, retry :: Effect Unit }

useBeforeLeave :: (BeforeLeave -> Effect Unit) -> Setup Unit
useBeforeLeave = Setup <<< runEffectFn1 useBeforeLeaveImpl

foreign import useBeforeLeaveImpl :: EffectFn1 (BeforeLeave -> Effect Unit) Unit
