-- | The Solid 2.0 Sierpinski demo: a smooth 60 fps animation while 364 slow
-- | async memos update 729 dots, all at once under one `loading`.
module Examples.SolidSite.Sierpinski
  ( app
  , main
  ) where

import Prelude

import Control.Promise (Promise, toAffE)
import Data.Number ((%))
import Data.Ord (abs)
import Data.Tuple.Nested ((/\))
import Effect (Effect)
import Effect.Timer (clearInterval, setInterval)
import Solid.Async (awaited, createAsync)
import Solid.Component (setup)
import Solid.Control as C
import Solid.DOM.HTML as H
import Solid.JSX (JSX, fragment, text)
import Solid.Setup (onSettled)
import Solid.Signal (Accessor, Async, createSignal, modify, set)
import Solid.Web (mountAt)

foreign import slowly :: forall a. a -> Effect (Promise a)
foreign import onFrame :: (Number -> Effect Unit) -> Effect (Effect Unit)

dot :: Number -> Number -> Async Int -> JSX
dot x y value = setup do
  hover /\ setHover <- createSignal false
  pure $ C.suspend value \n -> H.div
    { class: "dot"
    , style:
        { width: "25px"
        , height: "25px"
        , left: show (x - 12.5) <> "px"
        , top: show (y - 12.5) <> "px"
        , "border-radius": "12.5px"
        , "line-height": "25px"
        , background: hover <#> if _ then "#ff0" else "#61dafb"
        }
    , onMouseEnter: \_ -> set setHover true
    , onMouseLeave: \_ -> set setHover false
    }
    (hover >>= \isOver -> n <#> \shown -> if isOver then "**" <> show shown <> "**" else show shown)

-- region ex-sierpinski
triangle :: Number -> Number -> Number -> Accessor Int -> JSX
triangle x y size value = setup do
  slow /\ _ <- createAsync $ toAffE <<< slowly <$> value
  let
    half = size / 2.0
    child dx dy
      | half <= 25.0 = dot (x + dx) (y + dy) slow
      | otherwise = triangle (x + dx) (y + dy) half (awaited slow)
  pure $ fragment
    [ child 0.0 (-half / 2.0), child (-half) (half / 2.0), child half (half / 2.0) ]

app :: JSX
app = setup do
  elapsed /\ setElapsed <- createSignal 0.0
  seconds /\ setSeconds <- createSignal 0
  onSettled $ clearInterval <$> setInterval 1000 (modify setSeconds \s -> s `mod` 10 + 1)
  onSettled $ onFrame (set setElapsed)

  let
    scale = elapsed <#> \ms -> 1.0 + (5.0 - abs (5.0 - (ms / 1000.0) % 10.0)) / 10.0
    transform = scale <#> \s -> "scaleX(" <> show (s / 2.1) <> ") scaleY(0.7) translateZ(0.1px)"
  pure $ C.loading (text "Loading...") $
    H.div { class: "container", style: { transform } } [ triangle 0.0 0.0 1000.0 seconds ]

-- endregion

main :: Effect Unit
main = mountAt "app" app
