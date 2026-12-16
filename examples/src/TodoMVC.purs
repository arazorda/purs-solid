-- | Entrypoint for the TodoMVC example. See `Examples.TodoMVC.*` for the
-- | layered modules (`Api`, `Filter`, `Todos`, `App`).
module Examples.TodoMVC
  ( module App
  , main
  ) where

import Prelude

import Effect (Effect)
import Examples.TodoMVC.App (todoApp) as App
import Solid.Component as Component
import Solid.Web (mount)

main :: Effect Unit
main = mount (Component.element App.todoApp {})
