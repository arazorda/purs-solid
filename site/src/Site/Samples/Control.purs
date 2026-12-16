module Site.Samples.Control where

import Prelude

import Data.Generic.Rep (class Generic)
import Data.Maybe (Maybe)
import Solid.Control as Control
import Solid.DOM.HTML as H
import Solid.JSX (JSX, text)
import Solid.KeyedArray as Keyed
import Solid.Signal (Accessor)

type Todo = { id :: Int, title :: String }

-- region control
todoList :: Accessor (Keyed.KeyedArray "id" Int Todo) -> Accessor (Maybe String) -> JSX
todoList todos error = H.section {}
  [ Control.whenElse (Keyed.null <$> todos)
      (H.p {} "Nothing to do")
      (H.h2 {} "Todos")
  , H.ul {} $ Control.forEachBy todos \todo ->
      pure (H.li {} (_.title <$> todo))
  , Control.showMaybe error \message -> pure (H.p { role: "alert" } message)
  ]

-- endregion

-- region case
data Page = Home | Profile Int

derive instance Generic Page _

pageView :: Accessor Page -> JSX
pageView page =
  Control.caseOn Control.constructorName page \key latest -> pure case key of
    "Home" -> text "Home"
    _ -> text $ latest <#> case _ of
      Profile id -> "Profile " <> show id
      Home -> ""
-- endregion
