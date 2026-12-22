-- | Mutations submitted by a `<form method="post">`. When one finishes, the
-- | router applies its `Solid.Start.Response.Reply`.
module Solid.Router.Action
  ( FormAction
  , formAction
  , serverFormAction
  , getField
  , actionUrl
  , Submission
  , useSubmissions
  , onSubmit
  ) where

import Prelude

import Control.Promise (Promise, fromAff)
import Data.Argonaut.Core (Json)
import Data.Argonaut.Decode (printJsonDecodeError)
import Data.Either (either)
import Data.Function.Uncurried (Fn2, runFn2)
import Data.Maybe (Maybe(..))
import Data.Nullable (Nullable, toMaybe)
import Data.Traversable (traverse)
import Effect (Effect)
import Effect.Aff (Aff)
import Effect.Class (liftEffect)
import Effect.Exception (Error, error)
import Effect.Uncurried (EffectFn1, EffectFn2, runEffectFn1, runEffectFn2)
import Solid.Internal.Serializable (class Serializable, Browser, Reply, Server, decode, decodeEffect)
import Solid.Internal.Setup (Setup(..))
import Solid.Signal (Accessor)
import Solid.Start.ServerFunction (ServerFunction, Write)
import Web.XHR.FormData (FormData)

foreign import data FormAction :: Type -> Type

type role FormAction nominal

-- | An action that runs in the browser. The name must be unique.
formAction :: forall a. String -> (FormData -> Aff (Reply a)) -> FormAction a
formAction name run = runFn2 formActionImpl name \input -> fromAff (liftEffect (decodeEffect @Browser input) >>= run)

-- | Also works before the page's scripts have loaded.
foreign import serverFormAction :: forall a. ServerFunction Write FormData (Reply a) -> FormAction a

-- | The text of a form field.
getField :: String -> FormData -> Effect (Maybe String)
getField name form = toMaybe <$> runEffectFn2 getFieldImpl name form

foreign import getFieldImpl :: EffectFn2 String FormData (Nullable String)

-- | For the form's `action`.
foreign import actionUrl :: forall a. FormAction a -> String

-- | A finished submission with a result or an error. `clear` removes it.
type Submission a = { result :: Maybe a, error :: Maybe Error, clear :: Effect Unit }

useSubmissions :: forall a. Serializable Server a => FormAction a -> Setup (Accessor (Array (Submission a)))
useSubmissions form = Setup (map (map toSubmission) <$> runEffectFn1 useSubmissionsImpl form)
  where
  toSubmission { result, error: failure, clear } =
    either (\e -> { result: Nothing, error: Just (error (printJsonDecodeError e)), clear })
      { result: _, error: toMaybe failure, clear }
      (traverse (decode @Server) (toMaybe result))

-- | Runs as a submission starts, in its transaction, so optimistic writes made
-- | here revert when it finishes.
onSubmit :: forall a. FormAction a -> (FormData -> Effect Unit) -> Setup Unit
onSubmit form hook = Setup (runEffectFn2 onSubmitImpl form (decodeEffect @Browser >=> hook))

foreign import formActionImpl :: forall a. Fn2 String (Json -> Effect (Promise (Reply a))) (FormAction a)

foreign import useSubmissionsImpl
  :: forall a
   . EffectFn1 (FormAction a) (Accessor (Array { result :: Nullable Json, error :: Nullable Error, clear :: Effect Unit }))

foreign import onSubmitImpl :: forall a. EffectFn2 (FormAction a) (Json -> Effect Unit) Unit
