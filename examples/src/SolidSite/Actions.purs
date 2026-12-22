-- | Optimistic Actions, from the Solid 2.0 homepage: failed saves roll back
-- | without any undo code.
module Examples.SolidSite.Actions
  ( app
  , main
  ) where

import Prelude

import DOM.HTML.Indexed.InputType (InputType(..))
import Data.Either (either)
import Data.String as String
import Data.Tuple.Nested ((/\))
import Effect (Effect)
import Effect.Aff (Milliseconds(..), delay, error, launchAff_, message, throwError, try)
import Effect.Aff.Class (liftAff)
import Effect.Class (liftEffect)
import Effect.Ref as Ref
import Solid.Action (action)
import Solid.Component (setup)
import Solid.Control as C
import Solid.DOM (targetChecked, targetValue)
import Solid.DOM.HTML as H
import Solid.JSX (JSX, fragment, text)
import Solid.Reactivity (flush)
import Solid.Setup (liftSetup)
import Solid.Signal (createSignal, get, set)
import Solid.Store (at, createAsyncStore, eachWhere, focus, items, modify, push, update, value)
import Solid.Store as Store
import Solid.Web (mountAt)
import Web.Event.Event (preventDefault)

type Todo = { id :: Int, text :: String, done :: Boolean, pending :: Boolean }

-- region ex-actions
app :: JSX
app = setup do
  saved <- liftSetup $ Ref.new
    [ { id: 1, text: "Read the docs", done: true, pending: false }
    , { id: 2, text: "Try optimistic actions", done: false, pending: false }
    ]
  nextId <- liftSetup $ Ref.new 2
  failNext <- liftSetup $ Ref.new false
  draft /\ setDraft <- createSignal ""
  failure /\ setFailure <- createSignal ""
  todos <- createAsyncStore $ pure do
    delay (Milliseconds 200.0)
    { list: _ } <$> liftEffect (Ref.read saved)

  let
    save change = do
      delay (Milliseconds 1000.0)
      fails <- liftEffect $ Ref.read failNext <* Ref.write false failNext
      when fails $ throwError $ error "The server rejected that change."
      liftEffect $ Ref.modify_ change saved

    run optimistic change = launchAff_ do
      set setFailure ""
      outcome <- try $ action do
        update todos.setter $ at @"list" optimistic
        liftAff $ save change
        liftEffect todos.refresh
      set setFailure $ either message (const "") outcome

    toggle id = run
      (eachWhere (\todo -> todo.id == id) $ at @"done" (modify not) <> at @"pending" (Store.set true))
      (map \todo -> if todo.id == id then todo { done = not todo.done } else todo)

    add title = do
      id <- Ref.modify (_ + 1) nextId
      let todo = { id, text: title, done: false, pending: false }
      run (push todo { pending = true }) (_ <> [ todo ])

    submit event = do
      preventDefault event
      title <- String.trim <$> get draft
      set setDraft ""
      flush -- Or the action that follows would hold this write back.
      when (title /= "") $ add title

    todoItem row = H.label
      { style: { display: "block", opacity: value (focus @"pending" row) <#> if _ then "0.5" else "1" } }
      [ H.input { type: InputCheckbox, checked: value (focus @"done" row), onChange: \_ -> get (value (focus @"id" row)) >>= toggle }
      , text " "
      , text (value (focus @"text" row))
      ]

  pure $ C.awaitStore (H.p {} "Loading todos…") todos.store \store -> fragment
    [ H.form { onSubmit: submit }
        [ H.input { name: "text", placeholder: "New todo", value: draft, onInput: targetValue >=> set setDraft }
        , text " "
        , H.button {} "Add"
        ]
    , C.forEach (items (focus @"list" store)) todoItem
    , H.label {}
        [ H.input { type: InputCheckbox, onChange: targetChecked >=> flip Ref.write failNext }
        , text " Fail the next save"
        ]
    , H.p { role: "alert" } failure
    ]

-- endregion

main :: Effect Unit
main = mountAt "app" app
