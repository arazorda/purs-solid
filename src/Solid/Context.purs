-- | Context: values provided to a subtree. Every context has a default; for one
-- | that must be provided, use `Context (Maybe a)` with default `Nothing`.
module Solid.Context
  ( Context
  , createContext
  , useContext
  , provide
  ) where

import Data.Function.Uncurried (runFn3)
import Effect (Effect)
import Effect.Uncurried (EffectFn2, runEffectFn2, EffectFn1, runEffectFn1)
import Solid.Internal.Setup (Setup, SetupFor(..), runSetup)
import Solid.Internal.View (JSX, provideImpl)

foreign import data Context :: Type -> Type

type role Context nominal

-- | Allocate once and share the handle. The name is for diagnostics only.
createContext :: forall a. String -> a -> Effect (Context a)
createContext = runEffectFn2 createContextImpl

foreign import createContextImpl :: forall a. EffectFn2 String a (Context a)

-- | The nearest provided value, or the context's default.
useContext :: forall a. Context a -> Setup a
useContext context = Setup (runEffectFn1 useContextImpl context)

foreign import useContextImpl :: forall a. EffectFn1 (Context a) a

provide :: forall a. Context a -> a -> Setup JSX -> JSX
provide context value children = runFn3 provideImpl context value (runSetup children)
