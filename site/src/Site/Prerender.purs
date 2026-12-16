-- | Renders each route to HTML and head tags for `site/build.mjs`.
module Site.Prerender
  ( render
  ) where

import Prelude

import Data.Argonaut.Core (Json)
import Data.Either (Either, either)
import Effect (Effect)
import Effect.Exception (Error, throw, throwException)
import Site.App (shell, siteRouter, snippetsCodec)
import Solid.Application as Application
import Solid.Codec as Codec
import Solid.Router as Router
import Solid.Web.SSR as SSR

type RenderedRoute = { html :: String, head :: String }

render
  :: Json
  -> Effect
       { landing :: RenderedRoute
       , docs :: RenderedRoute
       , examples :: RenderedRoute
       , exTodo :: RenderedRoute
       , exAsync :: RenderedRoute
       , exStores :: RenderedRoute
       , exProjections :: RenderedRoute
       , exActions :: RenderedRoute
       , exSierpinski :: RenderedRoute
       , hydration :: String
       , snippetsScript :: String
       }
render rawSnippets = do
  snippetMap <- either throw pure (Codec.decode snippetsCodec rawSnippets)
  router <- siteRouter snippetMap
  let renderAt path = SSR.renderToStringWithHead {} (Router.routerViewAt path router shell) >>= orThrow
  landing <- renderAt "/"
  docs <- renderAt "/docs"
  examples <- renderAt "/examples"
  exTodo <- renderAt "/examples/todo"
  exAsync <- renderAt "/examples/async"
  exStores <- renderAt "/examples/stores"
  exProjections <- renderAt "/examples/projections"
  exActions <- renderAt "/examples/actions"
  exSierpinski <- renderAt "/examples/sierpinski"
  hydration <- SSR.hydrationScript >>= orThrow
  pure
    { landing
    , docs
    , examples
    , exTodo
    , exAsync
    , exStores
    , exProjections
    , exActions
    , exSierpinski
    , hydration
    , snippetsScript: Application.scriptData (Codec.encode snippetsCodec snippetMap)
    }

orThrow :: forall a. Either Error a -> Effect a
orThrow = either throwException pure
