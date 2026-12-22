-- | Renders every page, for `site/build.mjs`.
module Site.Prerender
  ( pages
  ) where

import Prelude

import Data.Traversable (for)
import Effect (Effect)
import Site.App (app)
import Site.Examples (examples)
import Solid.Router (routerViewAt)
import Solid.Web.SSR (hydrationScript, renderToString)

pages :: Effect (Array { path :: String, html :: String, head :: String })
pages = do
  { router, shell } <- app
  script <- hydrationScript {}
  for ([ "/", "/docs", "/examples" ] <> map _.path examples) \path -> do
    { html, head } <- renderToString {} (routerViewAt path router shell)
    pure { path, html, head: script <> head }
