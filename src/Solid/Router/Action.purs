-- | Mutations submitted by a `<form method="post">`. When one finishes, the
-- | router applies its `Solid.Start.Response.Reply`.
module Solid.Router.Action
  ( FormAction
  , formAction
  , serverFormAction
  , getField
  , getFields
  , getFile
  , getFiles
  , actionUrl
  , Submission
  , useSubmissions
  , useSubmissionsWhere
  , onSubmit
  , onSettled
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
import Web.File.File (File)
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

-- | All text values of a repeated form field (e.g. checkboxes or multi-select).
getFields :: String -> FormData -> Effect (Array String)
getFields name form = runEffectFn2 getFieldsImpl name form

-- | The first uploaded file for a form field.
getFile :: String -> FormData -> Effect (Maybe File)
getFile name form = toMaybe <$> runEffectFn2 getFileImpl name form

-- | All uploaded files for a form field.
getFiles :: String -> FormData -> Effect (Array File)
getFiles name form = runEffectFn2 getFilesImpl name form

foreign import getFieldImpl :: EffectFn2 String FormData (Nullable String)
foreign import getFieldsImpl :: EffectFn2 String FormData (Array String)
foreign import getFileImpl :: EffectFn2 String FormData (Nullable File)
foreign import getFilesImpl :: EffectFn2 String FormData (Array File)

-- | For the form's `action`.
foreign import actionUrl :: forall a. FormAction a -> String

-- | A finished submission with a result or an error. `clear` removes it and
-- | `retry` re-runs the action with the same `input`.
type Submission a =
  { input :: FormData
  , result :: Maybe a
  , error :: Maybe Error
  , clear :: Effect Unit
  , retry :: Effect Unit
  }

type RawSubmission =
  { input :: FormData
  , result :: Nullable Json
  , error :: Nullable Error
  , clear :: Effect Unit
  , retry :: Effect Unit
  }

toSubmission :: forall a. Serializable Server a => RawSubmission -> Submission a
toSubmission { input, result, error: failure, clear, retry } =
  either (\e -> { input, result: Nothing, error: Just (error (printJsonDecodeError e)), clear, retry })
    (\decoded -> { input, result: decoded, error: toMaybe failure, clear, retry })
    (traverse (decode @Server) (toMaybe result))

useSubmissions :: forall a. Serializable Server a => FormAction a -> Setup (Accessor (Array (Submission a)))
useSubmissions form = Setup (map (map toSubmission) <$> runEffectFn1 useSubmissionsImpl form)

-- | Like `useSubmissions`, keeping only submissions matching `predicate`.
useSubmissionsWhere
  :: forall a
   . Serializable Server a
  => FormAction a
  -> (FormData -> Boolean)
  -> Setup (Accessor (Array (Submission a)))
useSubmissionsWhere form predicate = Setup (map (map toSubmission) <$> runEffectFn2 useSubmissionsWhereImpl form predicate)

-- | Runs as a submission starts, in its transaction, so optimistic writes made
-- | here revert when it finishes.
onSubmit :: forall a. FormAction a -> (FormData -> Effect Unit) -> Setup Unit
onSubmit form hook = Setup (runEffectFn2 onSubmitImpl form (decodeEffect @Browser >=> hook))

-- | Runs when a submission settles with its decoded `Submission`.
onSettled :: forall a. Serializable Server a => FormAction a -> (Submission a -> Effect Unit) -> Setup Unit
onSettled form hook = Setup (runEffectFn2 onSettledImpl form (hook <<< toSubmission))

foreign import formActionImpl :: forall a. Fn2 String (Json -> Effect (Promise (Reply a))) (FormAction a)

foreign import useSubmissionsImpl :: forall a. EffectFn1 (FormAction a) (Accessor (Array RawSubmission))
foreign import useSubmissionsWhereImpl :: forall a. EffectFn2 (FormAction a) (FormData -> Boolean) (Accessor (Array RawSubmission))
foreign import onSubmitImpl :: forall a. EffectFn2 (FormAction a) (Json -> Effect Unit) Unit
foreign import onSettledImpl :: forall a. EffectFn2 (FormAction a) (RawSubmission -> Effect Unit) Unit
