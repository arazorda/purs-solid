module Examples.Hydration.Server
  ( renderPage
  ) where

import Prelude

import Control.Promise (Promise, fromAff)
import Effect (Effect)
import Effect.Class (liftEffect)
import Effect.Ref as Ref
import Examples.Hydration.App (app)
import Solid.Web.SSR (hydrationScript, renderToStringAsync)

-- | The page, and how often it loaded the greeting. The client script isn't
-- | `async`, since it must run after the scripts with the serialized data.
renderPage :: Effect (Promise { html :: String, fetches :: Int })
renderPage = fromAff do
  fetches <- liftEffect $ Ref.new 0
  body <- renderToStringAsync {} $ app { onFetch: Ref.modify_ (_ + 1) fetches }
  script <- liftEffect $ hydrationScript {}
  { html: page script body, fetches: _ } <$> liftEffect (Ref.read fetches)
  where
  page script body = """<!doctype html><html><head><meta charset="utf-8"><title>hydration</title>""" <> script
    <> """</head><body><div id="app">"""
    <> body
    <> """</div><script>for (const el of document.querySelectorAll("#app *")) el.__ssr = true;</script>"""
    <> """<script src="/client.js"></script></body></html>"""
