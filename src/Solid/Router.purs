-- | Routes are matched by a path that is parsed at compile time, so a page
-- | gets exactly the params that its path declares. Link with plain anchors
-- | and `href`: `H.a { href: href @"/users/:id" { id } } "Profile"`.
module Solid.Router
  ( module Exports
  , Route
  , route
  , RouteOptions
  , routeWith
  , layout
  , Router
  , RouterOptions
  , createRouter
  , routerView
  , routerViewAt
  , History
  , browserHistory
  , hashHistory
  , memoryHistory
  , Location
  , useLocation
  , useSearchParam
  , useMatch
  , useIsRouting
  , NavigateOptions
  , useNavigate
  , useNavigateWith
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
import Prim.Row as Row
import Solid.Internal.Setup (class MonadReactive, Setup(..), liftReactive)
import Solid.JSX (JSX)
import Solid.Router.Path (class PathParams, RoutePattern, routePattern)
import Solid.Router.Path (class PathParams, href) as Exports
import Solid.Signal (Accessor)
import Type.Proxy (Proxy(..))

foreign import data Route :: Type

-- | `route @"/users/:id" \params -> ...`.
route :: forall @path params. IsSymbol path => PathParams path params => (Accessor (Record params) -> JSX) -> Route
route = routeWith @path {}

type RouteOptions params =
  ( -- | Runs before the route renders, and when a link to it is hovered: start
    -- | loading its data here with `Solid.Router.Query.prefetch`.
    preload :: Record params -> Effect Unit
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
routeWith options render = routeImpl fromNullable (toPattern @path) options (\params _ -> render params) []

-- | Wraps the matched child route, whose path is relative to this one.
layout
  :: forall @path params
   . IsSymbol path
  => PathParams path params
  => (Accessor (Record params) -> JSX -> JSX)
  -> Array Route
  -> Route
layout = routeImpl fromNullable (toPattern @path) {}

toPattern :: forall @path. IsSymbol path => RoutePattern
toPattern = routePattern (reflectSymbol (Proxy @path))

type FromNullable = forall a. Nullable a -> Maybe a

fromNullable :: FromNullable
fromNullable = toMaybe

foreign import routeImpl
  :: forall params options
   . FromNullable
  -> RoutePattern
  -> { | options }
  -> (Accessor (Record params) -> JSX -> JSX)
  -> Array Route
  -> Route

foreign import data Router :: Type

type RouterOptions =
  ( -- | A path prefix for all routes.
    base :: String
  -- | `browserHistory` by default.
  , history :: History
  -- | Runs once per page load or request.
  , preload :: Effect Unit
  -- | Preload a route when a link to it is hovered or focused.
  , preloadLinks :: Boolean
  , scrollRestoration :: Boolean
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

-- | The first value of a query param. Writing `Nothing` removes it.
useSearchParam :: String -> Setup (Accessor (Maybe String) /\ (Maybe String -> Effect Unit))
useSearchParam name = Setup do
  param <- runEffectFn1 useSearchParamImpl name
  pure ((toMaybe <$> param.get) /\ (runEffectFn1 param.set <<< toNullable))

foreign import useSearchParamImpl
  :: EffectFn1 String { get :: Accessor (Nullable String), set :: EffectFn1 (Nullable String) Unit }

-- | The params of `path` while the location matches it.
useMatch :: forall @path params. IsSymbol path => PathParams path params => Setup (Accessor (Maybe (Record params)))
useMatch = Setup (map toMaybe <$> runEffectFn2 useMatchImpl fromNullable (toPattern @path))

foreign import useMatchImpl :: forall params. EffectFn2 FromNullable RoutePattern (Accessor (Nullable (Record params)))

-- | `true` while a navigation is loading the next route.
useIsRouting :: Setup (Accessor Boolean)
useIsRouting = Setup useIsRoutingImpl

foreign import useIsRoutingImpl :: Effect (Accessor Boolean)

type NavigateOptions =
  ( replace :: Boolean
  , scroll :: Boolean
  )

useNavigate :: Setup (String -> Effect Unit)
useNavigate = useNavigateWith {}

-- | Takes any subset of `NavigateOptions`.
useNavigateWith :: forall given missing. Row.Union given missing NavigateOptions => { | given } -> Setup (String -> Effect Unit)
useNavigateWith = Setup <<< runEffectFn1 useNavigateImpl

foreign import useNavigateImpl :: forall options. EffectFn1 { | options } (String -> Effect Unit)

-- | `retry` leaves after all, without asking again.
type BeforeLeave = { to :: String, preventDefault :: Effect Unit, retry :: Effect Unit }

useBeforeLeave :: (BeforeLeave -> Effect Unit) -> Setup Unit
useBeforeLeave = Setup <<< runEffectFn1 useBeforeLeaveImpl

foreign import useBeforeLeaveImpl :: EffectFn1 (BeforeLeave -> Effect Unit) Unit
