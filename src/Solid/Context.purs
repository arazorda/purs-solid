module Solid.Context
  ( Context
  , createContext
  , useContext
  , provide
  ) where

import Data.Function.Uncurried (Fn3, runFn3)
import Effect.Uncurried (EffectFn1, runEffectFn1)
import Solid.Internal.Setup (Setup(..))
import Solid.JSX (JSX)

foreign import data Context :: Type -> Type

type role Context nominal

-- | Define it at the top level with its default value.
foreign import createContext :: forall a. a -> Context a

-- | The nearest provided value, or the default.
useContext :: forall a. Context a -> Setup a
useContext context = Setup (runEffectFn1 useContextImpl context)

foreign import useContextImpl :: forall a. EffectFn1 (Context a) a

provide :: forall a. Context a -> a -> JSX -> JSX
provide = runFn3 provideImpl

foreign import provideImpl :: forall a. Fn3 (Context a) a JSX JSX
