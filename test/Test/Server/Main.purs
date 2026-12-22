module Test.Server.Main where

import Prelude

import Effect (Effect)
import Test.Server.SSR as SSR
import Test.Server.Start as Start
import Test.Spec.Reporter (consoleReporter)
import Test.Spec.Runner.Node (runSpecAndExitProcess)

main :: Effect Unit
main = runSpecAndExitProcess [ consoleReporter ] do
  SSR.spec
  Start.spec
