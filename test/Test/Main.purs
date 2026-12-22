module Test.Main where

import Prelude

import Effect (Effect)
import Test.Client.Async as Async
import Test.Client.Reactivity as Reactivity
import Test.Client.Router as Router
import Test.Client.Store as Store
import Test.Client.View as View
import Test.Spec.Reporter (consoleReporter)
import Test.Spec.Runner.Node (runSpecAndExitProcess)

main :: Effect Unit
main = runSpecAndExitProcess [ consoleReporter ] do
  Reactivity.spec
  Async.spec
  Store.spec
  View.spec
  Router.spec
