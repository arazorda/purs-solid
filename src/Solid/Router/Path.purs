-- | Route paths, parsed at compile time: `:name` is a `String`, `:name?` a
-- | `Maybe String`, and `*name`, the rest of the path, a `String`.
-- |
-- | ```purescript
-- | href @"/users/:id/:tab?" { id: "42", tab: Nothing } -- "/users/42"
-- | ```
module Solid.Router.Path
  ( class PathParams
  , class Parse
  , class Step
  , class Param
  , RoutePattern
  , routePattern
  , href
  ) where

import Data.Function.Uncurried (Fn3, runFn3)
import Data.Maybe (Maybe)
import Data.Nullable (Nullable, toNullable)
import Data.Symbol (class IsSymbol, reflectSymbol)
import Prim.Row as Row
import Prim.Symbol as Symbol
import Prim.TypeError (class Fail, Text)
import Type.Proxy (Proxy(..))

-- | `params` is the row of params that `path` declares.
class PathParams :: Symbol -> Row Type -> Constraint
class PathParams path params | path -> params

instance Parse "" "" path params => PathParams path params

-- `kind` is ":" or "*" while reading the param `name`, and "" in between.
class Parse :: Symbol -> Symbol -> Symbol -> Row Type -> Constraint
class Parse kind name rest params | kind name rest -> params

instance Parse "" name "" ()
else instance Param name String () params => Parse kind name "" params
else instance (Symbol.Cons head tail rest, Step kind name head tail params) => Parse kind name rest params

class Step :: Symbol -> Symbol -> Symbol -> Symbol -> Row Type -> Constraint
class Step kind name head tail params | kind name head tail -> params

instance Parse ":" "" tail params => Step "" name ":" tail params
else instance Parse "*" "" tail params => Step "" name "*" tail params
else instance Parse "" "" tail params => Step "" name head tail params
else instance (Parse "" "" tail rest, Param name String rest params) => Step kind name "/" tail params
else instance (Parse "" "" tail rest, Param name (Maybe String) rest params) => Step kind name "?" tail params
else instance (Symbol.Append name head name', Parse kind name' tail params) => Step kind name head tail params

class Param :: Symbol -> Type -> Row Type -> Row Type -> Constraint
class Param name value rest params | name value rest -> params

instance Fail (Text "A route param needs a name") => Param "" value rest params
else instance (Row.Lacks name rest, Row.Cons name value rest params) => Param name value rest params

-- | A path parsed at run time.
foreign import data RoutePattern :: Type

foreign import routePattern :: String -> RoutePattern

-- | The URL of a route. Params are encoded, and a `Nothing` left out.
href :: forall @path params. IsSymbol path => PathParams path params => Record params -> String
href = runFn3 hrefImpl toNullable (routePattern (reflectSymbol (Proxy @path)))

foreign import hrefImpl :: forall params. Fn3 (Maybe String -> Nullable String) RoutePattern (Record params) String
