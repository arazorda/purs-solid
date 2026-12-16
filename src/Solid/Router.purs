-- | Paths are parsed at compile time, so a route's component receives exactly
-- | the params its path declares. Use `page` to run cached queries and hooks
-- | in `RouteSetup`. Build links with ordinary anchors and a checked URL
-- | (`H.a { href: urlOrHash (href @"/users/:id" { id }) } "Profile"`).
-- | The router intercepts same-origin
-- | clicks and marks links with `aria-current="page"` on exact pathname and
-- | query matches.
module Solid.Router
  ( Route
  , module Routing
  , Page
  , page
  , branch
  , RouteProps
  , RouteOptions
  , PreloadArgs
  , route
  , routeWith
  , layout
  , layoutWith
  , layoutLazy
  , layoutLazyWith
  , lazyRoutes
  , LazyRoutes
  , Router
  , History
  , RouterOptions
  , browserHistory
  , hashHistory
  , memoryHistory
  , createRouter
  , routerView
  , routerViewAt
  , Location
  , useLocation
  , pathname
  , search
  , hash
  , locationState
  , locationKey
  , useIsRouting
  , useMatch
  , LinkState
  , useLinkState
  , useResolvedPath
  , usePreloadRoute
  , BeforeLeave
  , useBeforeLeave
  , retryLeave
  , forceRetryLeave
  , Navigate
  , NavigateOptions
  , useNavigate
  , navigate
  , navigateWith
  , navigateTo
  , go
  , module Exports
  ) where

import Prelude

import Data.Argonaut.Core (Json)
import Data.Maybe (Maybe(..))
import Data.Nullable (Nullable, toMaybe, toNullable)
import Data.Symbol (class IsSymbol, reflectSymbol)
import Effect (Effect)
import Effect.Uncurried (EffectFn1, EffectFn2, EffectFn3, runEffectFn1, runEffectFn2, runEffectFn3)
import Prim.Row as Row
import Solid.Internal.Scope (class CanWrite, write)
import Solid.Control as Control
import Solid.Internal.Setup (RouteSetup) as Routing
import Solid.Internal.Setup (class MonadReactive, RouteSetup, SetupFor(..), liftReactive, runSetup)
import Solid.Internal.View (JSX, Realized, realize)
import Solid.Refined as Refined
import Solid.Router.Path (class PathParams, RoutePattern, href, routePattern)
import Solid.Router.Path (href) as Exports
import Solid.Signal (Accessor)
import Type.Proxy (Proxy(..))
import Unsafe.Coerce (unsafeCoerce)

foreign import data Route :: Type

-- | `children` is the matched child route (for a layout).
type RouteProps params =
  { params :: Accessor { | params }
  , children :: JSX
  }

type Page params = RouteProps params -> RouteSetup JSX

-- | A leaf page receives the reactive parameters directly.
page :: forall params. (Accessor { | params } -> RouteSetup JSX) -> Page params
page render props = render props.params

-- | Create a child with route capabilities when a key is present.
branch :: forall a. Accessor (Maybe a) -> (a -> RouteSetup JSX) -> JSX -> RouteSetup JSX
branch key render fallback = pure $ Control.showMaybeKeyedElse key (Setup <<< runSetup <<< render) fallback

type RouteOptions params =
  ( -- | Runs before the route renders and when a link to it is hovered: start
    -- | loading its data here (`Solid.Router.Query.prefetch`).
    preload :: PreloadArgs params -> Effect Unit
  )

-- | `intent` is `"initial"`, `"navigate"`, `"native"` or `"preload"`.
type PreloadArgs params = { params :: { | params }, intent :: String }

-- | `route @"/users/:id<int>/:tab?" \props -> ...` (optional params are `Maybe`).
route
  :: forall @path params
   . IsSymbol path
  => PathParams path params
  => Page params
  -> Route
route = routeWith @path {}

-- | Takes any subset of `RouteOptions`.
routeWith
  :: forall @path params given missing
   . IsSymbol path
  => PathParams path params
  => Row.Union given missing (RouteOptions params)
  => { | given }
  -> Page params
  -> Route
routeWith options render = layoutWith @path options render []

-- | Render the matched child with `props.children`. Child paths are relative
-- | to this one.
layout
  :: forall @path params
   . IsSymbol path
  => PathParams path params
  => Page params
  -> Array Route
  -> Route
layout = layoutWith @path {}

layoutWith
  :: forall @path params given missing
   . IsSymbol path
  => PathParams path params
  => Row.Union given missing (RouteOptions params)
  => { | given }
  -> Page params
  -> Array Route
  -> Route
layoutWith options render children = defineRoute @path options render (unsafeCoerce children)

-- | Use lazyRoutes Admin.routes to defer a typed array of child routes.
foreign import data LazyRoutes :: Type
foreign import lazyRoutes :: Array Route -> LazyRoutes

layoutLazy
  :: forall @path params
   . IsSymbol path
  => PathParams path params
  => LazyRoutes
  -> Page params
  -> Route
layoutLazy = layoutLazyWith @path {}

layoutLazyWith
  :: forall @path params given missing
   . IsSymbol path
  => PathParams path params
  => Row.Union given missing (RouteOptions params)
  => { | given }
  -> LazyRoutes
  -> Page params
  -> Route
layoutLazyWith options children render = defineRoute @path options render (unsafeCoerce children)

defineRoute
  :: forall @path params options
   . IsSymbol path
  => PathParams path params
  => { | options }
  -> Page params
  -> RouteChildren
  -> Route
defineRoute options render children =
  routeImpl
    { pattern: routePattern (reflectSymbol (Proxy :: Proxy path))
    , options
    , render: \props -> runSetup (render props)
    , children
    , just: Just
    , nothing: Nothing
    , realize
    }

-- | `Array Route` or a loader produced by `lazyRoutes`.
foreign import data RouteChildren :: Type

foreign import routeImpl
  :: forall params options
   . { pattern :: RoutePattern
     , options :: { | options }
     , render :: RouteProps params -> Effect JSX
     , children :: RouteChildren
     , just :: forall a. a -> Maybe a
     , nothing :: forall a. Maybe a
     , realize :: JSX -> Realized
     }
  -> Route

foreign import data Router :: Type

foreign import data History :: Type

browserHistory :: forall m. MonadReactive m => m History
browserHistory = liftReactive browserHistoryImpl

hashHistory :: forall m. MonadReactive m => m History
hashHistory = liftReactive hashHistoryImpl

-- | Starts at the given URL.
memoryHistory :: forall m. MonadReactive m => String -> m History
memoryHistory url = liftReactive (memoryHistoryImpl url)

foreign import browserHistoryImpl :: Effect History
foreign import hashHistoryImpl :: Effect History
foreign import memoryHistoryImpl :: String -> Effect History

type RouterOptions =
  ( -- | A path prefix for all routes (e.g. `"/app"`).
    base :: String
  -- | Browser history when left out.
  , history :: History
  -- | Warms app-wide data once per mount or request.
  , preload :: Effect Unit
  , singleFlight :: Boolean
  -- | The path prefix of server action URLs.
  , actionBase :: String
  -- | Only intercept links marked with `link` (instead of every same-origin link).
  , explicitLinks :: Boolean
  -- | Preload route code and data on link hover and focus.
  , preloadLinks :: Boolean
  , scrollRestoration :: Boolean
  , transformUrl :: String -> String
  )

-- | The route tree is fixed. Takes `routes` and any subset of `RouterOptions`.
-- | Works in `Effect` or `Setup`.
createRouter
  :: forall m given missing
   . MonadReactive m
  => Row.Union given missing RouterOptions
  => { routes :: Array Route | given }
  -> m Router
createRouter options = liftReactive (runEffectFn1 createRouterImpl options)

foreign import createRouterImpl :: forall options. EffectFn1 { | options } Router

-- | `root` wraps the matched route (the app shell).
routerView :: Router -> (JSX -> RouteSetup JSX) -> JSX
routerView router root = routerViewImpl router (toNullable Nothing) (runSetup <<< root) realize

-- | For server rendering when no request event provides the URL (static
-- | rendering, tests).
routerViewAt :: String -> Router -> (JSX -> RouteSetup JSX) -> JSX
routerViewAt url router root = routerViewImpl router (toNullable (Just url)) (runSetup <<< root) realize

foreign import routerViewImpl :: Router -> Nullable String -> (JSX -> Effect JSX) -> (JSX -> Realized) -> JSX

foreign import data Location :: Type

useLocation :: RouteSetup Location
useLocation = Setup useLocationImpl

foreign import useLocationImpl :: Effect Location

foreign import pathname :: Location -> Accessor String

foreign import search :: Location -> Accessor String

foreign import hash :: Location -> Accessor String

-- | The `state` the navigation passed, if any.
locationState :: Location -> Accessor (Maybe Json)
locationState location = toMaybe <$> locationStateImpl location

foreign import locationStateImpl :: Location -> Accessor (Nullable Json)

-- | Identifies the history entry.
foreign import locationKey :: Location -> Accessor String

-- | `true` while a navigation (and the next route's data) is in progress.
useIsRouting :: RouteSetup (Accessor Boolean)
useIsRouting = Setup useIsRoutingImpl

foreign import useIsRoutingImpl :: Effect (Accessor Boolean)

-- | The params of `path` while the location matches it:
-- | `useMatch @"/users/:id<int>"` is an `Accessor (Maybe { id :: Int })`.
useMatch :: forall @path params. IsSymbol path => PathParams path params => RouteSetup (Accessor (Maybe { | params }))
useMatch = Setup (runEffectFn1 useMatchImpl { pattern: routePattern (reflectSymbol (Proxy :: Proxy path)), just: Just, nothing: Nothing })

foreign import useMatchImpl
  :: forall params
   . EffectFn1 { pattern :: RoutePattern, just :: forall a. a -> Maybe a, nothing :: forall a. Maybe a } (Accessor (Maybe { | params }))

-- | `active` follows the pathname, including descendants. `current` requires
-- | an exact pathname and query match. `pending` marks the navigation target.
type LinkState =
  { active :: Accessor Boolean
  , current :: Accessor Boolean
  , pending :: Accessor Boolean
  }

useLinkState :: Accessor String -> RouteSetup LinkState
useLinkState to = Setup (runEffectFn1 useLinkStateImpl to)

foreign import useLinkStateImpl :: EffectFn1 (Accessor String) LinkState

-- | Resolves a path against the current route, as an `href` would be.
useResolvedPath :: Accessor String -> RouteSetup (Accessor (Maybe String))
useResolvedPath path = Setup (map toMaybe <$> runEffectFn1 useResolvedPathImpl path)

foreign import useResolvedPathImpl :: EffectFn1 (Accessor String) (Accessor (Nullable String))

-- | Loads a URL's route code and data ahead of navigating there.
usePreloadRoute :: RouteSetup (String -> Effect Unit)
usePreloadRoute = Setup usePreloadRouteImpl

foreign import usePreloadRouteImpl :: Effect (String -> Effect Unit)

-- | A navigation away from the current route. `preventDefault` blocks it;
-- | `retry` tries it again, and `forceRetry` without asking the handlers.
type BeforeLeave =
  { to :: String
  , defaultPrevented :: Boolean
  , preventDefault :: Effect Unit
  , retry :: Effect Unit
  , forceRetry :: Effect Unit
  }

useBeforeLeave :: (BeforeLeave -> Effect Unit) -> RouteSetup Unit
useBeforeLeave listener = Setup (runEffectFn1 useBeforeLeaveImpl listener)

retryLeave :: forall m. CanWrite m => BeforeLeave -> m Unit
retryLeave leave = write leave.retry

forceRetryLeave :: forall m. CanWrite m => BeforeLeave -> m Unit
forceRetryLeave leave = write leave.forceRetry

foreign import useBeforeLeaveImpl :: EffectFn1 (BeforeLeave -> Effect Unit) Unit

foreign import data Navigate :: Type

type NavigateOptions =
  ( replace :: Boolean
  , scroll :: Boolean
  -- | Resolve relative to the current route (like an `href`).
  , resolve :: Boolean
  -- | Read back with `locationState`.
  , state :: Json
  )

useNavigate :: RouteSetup Navigate
useNavigate = Setup useNavigateImpl

foreign import useNavigateImpl :: Effect Navigate

-- | Call from an event handler or effect.
navigate :: forall m. CanWrite m => Navigate -> String -> m Unit
navigate = navigateWith {}

-- | Takes any subset of `NavigateOptions`.
navigateWith
  :: forall m given missing
   . CanWrite m
  => Row.Union given missing NavigateOptions
  => { | given }
  -> Navigate
  -> String
  -> m Unit
navigateWith options nav to = write (runEffectFn3 navigateImpl nav to options)

-- | `navigateTo @"/users/:id<int>" nav { id: 42 }`.
navigateTo
  :: forall @path m params
   . CanWrite m
  => IsSymbol path
  => PathParams path params
  => Navigate
  -> { | params }
  -> m Unit
navigateTo nav params = navigate nav (Refined.href (href @path params))

foreign import navigateImpl :: forall options. EffectFn3 Navigate String { | options } Unit

-- | `go nav (-1)` is back.
go :: forall m. CanWrite m => Navigate -> Int -> m Unit
go nav delta = write (runEffectFn2 goImpl nav delta)

foreign import goImpl :: EffectFn2 Navigate Int Unit
