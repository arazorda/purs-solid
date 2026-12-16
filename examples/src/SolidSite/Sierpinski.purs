-- | Solid 2.0 Sierpinski triangle demo: 60fps requestAnimationFrame scale
-- | animation running smoothly while 364 idle-callback async memos update 729
-- | hoverable dots atomically under one shared Loading boundary.
module Examples.SolidSite.Sierpinski
  ( app
  , main
  ) where

import Prelude

import Data.Tuple.Nested ((/\))
import Effect (Effect)
import Solid.Async as Async
import Solid.Browser as Browser
import Solid.Component as Component
import Solid.Control as Control
import Solid.DOM.HTML as H
import Solid.Event as Event
import Solid.JSX (text)
import Solid.JSX as JSX
import Solid.Owned as Owned
import Solid.Reactivity (createMemo)
import Solid.Scope as Scope
import Solid.Setup (newRef)
import Solid.Signal (Async, createSignal, modify_, set)
import Solid.Signal as Signal
import Solid.Web (mountAt)

target :: Number
target = 25.0

mod10 :: Number -> Number
mod10 x
  | x >= 10.0 = mod10 (x - 10.0)
  | x < 0.0 = mod10 (x + 10.0)
  | otherwise = x

slowWork :: Async.Load Unit
slowWork = do
  Browser.idle
  start <- Async.perform Browser.now
  spinUntil (start + 0.8)

spinUntil :: Number -> Async.Load Unit
spinUntil deadline = do
  t <- Async.perform Browser.now
  if t < deadline then spinUntil deadline else pure unit

type TriangleProps =
  { x :: Number
  , y :: Number
  , s :: Number
  , value :: Async Int
  , boundary :: Control.Boundary
  }

dot :: Component.Component TriangleProps
dot = Component.component \props -> do
  hover /\ setHover <- createSignal false
  let n = Control.suspend props.boundary props.value
  pure $ H.div
    { class: "dot"
    , style:
        { width: show props.s <> "px"
        , height: show props.s <> "px"
        , left: show props.x <> "px"
        , top: show props.y <> "px"
        , "border-radius": show (props.s / 2.0) <> "px"
        , "line-height": show props.s <> "px"
        , background: hover <#> \h -> if h then "#ff0" else "#61dafb"
        }
    , onMouseEnter: Event.handler \_ -> set setHover true
    , onMouseLeave: Event.handler \_ -> set setHover false
    }
    ((\h v -> if h then "**" <> show v <> "**" else show v) <$> hover <*> n)

-- region ex-sierpinski
triangle :: Component.Component TriangleProps
triangle = Component.component \props ->
  if props.s <= target then
    pure $ Component.element dot
      { x: props.x - target / 2.0
      , y: props.y - target / 2.0
      , s: target
      , value: props.value
      , boundary: props.boundary
      }
  else do
    let s = props.s / 2.0
    slowValue /\ _ <- Async.createAsyncFrom (props.value <#> \n -> slowWork $> n)
    pure $ JSX.fragment
      [ Component.element triangle { x: props.x, y: props.y - s / 2.0, s, value: slowValue, boundary: props.boundary }
      , Component.element triangle { x: props.x - s, y: props.y + s / 2.0, s, value: slowValue, boundary: props.boundary }
      , Component.element triangle { x: props.x + s, y: props.y + s / 2.0, s, value: slowValue, boundary: props.boundary }
      ]

app :: Component.Component {}
app = Component.scoped \_ -> do
  elapsed /\ setElapsed <- createSignal 0.0
  seconds /\ setSeconds <- createSignal 0
  startRef <- Component.setup (newRef (-1.0))

  scale <- createMemo $ elapsed <#> \ms ->
    let
      e = mod10 (ms / 1000.0)
    in
      1.0 + (if e > 5.0 then 10.0 - e else e) / 10.0

  Owned.onSettled $ Scope.interval 1000 (modify_ setSeconds \s -> (s `mod` 10) + 1)
  Owned.onSettled $ Browser.onAnimationFrame \ts -> do
    start <- Event.modifyRef (\s -> if s < 0.0 then ts else s) startRef
    set setElapsed (ts - start)

  pure $ Control.loadingScope (text "Loading...") \boundary ->
    H.div
      { class: "container"
      , style:
          { transform: scale <#> \s -> "scaleX(" <> show (s / 2.1) <> ") scaleY(0.7) translateZ(0.1px)" }
      }
      [ Component.element triangle
          { x: 0.0
          , y: 0.0
          , s: 1000.0
          , value: Signal.toAsync seconds
          , boundary
          }
      ]

-- endregion

main :: Effect Unit
main = mountAt "app" (Component.element app {})
