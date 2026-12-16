module Site.Toc
  ( Section(..)
  , sections
  , sectionId
  , sectionTitle
  , toc
  ) where

import Prelude
import Solid.Refined (urlOrHash)

import Data.Array (filter, last, zip)
import Data.Maybe (fromMaybe, maybe)
import Data.Traversable (for)
import Data.Tuple (Tuple(..), fst)
import Data.Tuple.Nested ((/\))
import Solid.Component as Component
import Solid.DOM.Aria as Aria
import Solid.DOM.HTML as H
import Solid.Event as Event
import Solid.JSX (fragment)
import Solid.Lifecycle (onSettled)
import Solid.Scope as Scope
import Solid.Signal (createSignal, set)

data Section
  = Install
  | TypeSafety
  | Components
  | Reactivity
  | ControlFlow
  | Stores
  | Async
  | Router
  | Ssr
  | StartMode
  | SolidDifferences
  | Testing

derive instance Eq Section

sections :: Array Section
sections =
  [ Install
  , TypeSafety
  , Components
  , Reactivity
  , ControlFlow
  , Stores
  , Async
  , Router
  , Ssr
  , StartMode
  , SolidDifferences
  , Testing
  ]

sectionId :: Section -> String
sectionId = case _ of
  Install -> "install"
  TypeSafety -> "type-safety"
  Components -> "components"
  Reactivity -> "reactivity"
  ControlFlow -> "control-flow"
  Stores -> "stores"
  Async -> "async"
  Router -> "router"
  Ssr -> "ssr"
  StartMode -> "start-mode"
  SolidDifferences -> "solid-differences"
  Testing -> "testing"

sectionTitle :: Section -> String
sectionTitle = case _ of
  Install -> "Install"
  TypeSafety -> "Type safety and enforcement"
  Components -> "Components and elements"
  Reactivity -> "Signals, memos and effects"
  ControlFlow -> "Control flow"
  Stores -> "Stores"
  Async -> "Async data"
  Router -> "Router"
  Ssr -> "Server rendering and hydration"
  StartMode -> "Start mode"
  SolidDifferences -> "Solid 2 + TS vs. purs-solid"
  Testing -> "Testing"

-- | The guide's contents, marking the section being read.
toc :: Component.Component {}
toc = Component.component \_ -> do
  current /\ setCurrent <- createSignal Install
  onSettled (Scope.onScroll (reading >>= set setCurrent))
  pure $ fragment
    [ H.p {} "Guide"
    , H.ol {} $ sections <#> \section ->
        H.li {} $ H.a
          { href: urlOrHash ("#" <> sectionId section)
          , class: { active: (_ == section) <$> current }
          , "aria-current": (\open -> if open == section then Aria.Location else Aria.NotCurrent) <$> current
          }
          (sectionTitle section)
    ]

reading :: Event.Event Section
reading = do
  { bottom, height } <- Event.viewport
  tops <- for sections (Event.bounds <<< sectionId)
  let passed = fst <$> filter (\(Tuple _ top) -> maybe false (_ <= 96.0) top) (zip sections tops)
  pure
    if bottom >= height - 2.0 then fromMaybe Install (last sections)
    else fromMaybe Install (last passed)
