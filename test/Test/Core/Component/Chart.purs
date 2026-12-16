module Test.Core.Component.Chart
  ( chart
  ) where

import Prelude

import Solid.Component as Component
import Solid.JSX as JSX

chart :: Component.ComponentFor Component.Browser { name :: String }
chart = Component.browserComponent \props -> pure (JSX.text ("hello " <> props.name))
