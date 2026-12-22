-- | A `JSX` value describes UI. Each place it's rendered creates its own DOM.
module Solid.JSX
  ( JSX
  , class Binding
  , text
  , reactive
  , fragment
  , empty
  ) where

import Solid.Internal.Tracked (Accessor)

foreign import data JSX :: Type

-- | `v` is an `a` or an `Accessor a`. FFI code tells them apart with `typeof`,
-- | so `a` must not be a function.
class Binding :: Type -> Type -> Constraint
class Binding v a | v -> a

instance Binding (Accessor a) a
else instance Binding a a

text :: forall v. Binding v String => v -> JSX
text = textImpl

foreign import textImpl :: forall v. v -> JSX

-- | Re-creates its content when the value changes. `Solid.Control` keeps DOM
-- | that a list or condition can reuse.
foreign import reactive :: Accessor JSX -> JSX

foreign import fragment :: Array JSX -> JSX

foreign import empty :: JSX
