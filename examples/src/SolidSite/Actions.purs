-- | Solid 2.0 homepage Optimistic Actions example: optimistic todo list with
-- | automatic rollback on failed saves and zero undo code.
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
import Effect.Aff (Milliseconds(..))
import Effect.Exception as Exception
import Solid.Action as Action
import Solid.Async as Async
import Solid.Component as Component
import Solid.Control as Control
import Solid.DOM.HTML as H
import Solid.Event as Event
import Solid.JSX (text)
import Solid.JSX as JSX
import Solid.Scope as Scope
import Solid.Setup (newRef)
import Solid.Signal (bindingSetter, bindingValue, createBinding, createSignal, set)
import Solid.Store (focusKey, value)
import Solid.Store as Store
import Solid.Web (mountAt)

type Todo =
  { id :: Int
  , text :: String
  , done :: Boolean
  , pending :: Boolean
  }

initialTodos :: Array Todo
initialTodos =
  [ { id: 1, text: "Read the docs", done: true, pending: false }
  , { id: 2, text: "Try optimistic actions", done: false, pending: false }
  ]

-- region ex-actions
app :: Component.Component {}
app = Component.scoped \_ -> do
  saved <- Component.setup (newRef initialTodos)
  nextId <- Component.setup (newRef 2)
  failNext <- Component.setup (newRef false)
  draft <- createBinding ""
  errorMsg /\ setError <- createSignal ""
  task <- Event.createTask Event.Parallel

  todos <- Component.setup $ Store.createOptimisticProjectionAsync
    ( pure do
        Async.delay (Milliseconds 200.0)
        list <- Async.perform (Scope.readRef saved)
        pure (Store.set list)
    )
    ([] :: Array Todo)

  let
    save updateList = do
      Async.delay (Milliseconds 1000.0)
      shouldFail <- Async.perform (Scope.readRef failNext)
      if shouldFail then do
        Async.perform (Scope.writeRef false failNext)
        Async.fail (Exception.error "The server rejected that change.")
      else
        Async.perform (Scope.modifyRef updateList saved)

    toggle id = do
      Store.updateOptimistic todos.setter $
        Store.eachWhere (\todo -> todo.id == id)
          (Store.atKey @"done" (Store.modify not) <> Store.atKey @"pending" (Store.set true))
      Action.await (save (map (\t -> if t.id == id then t { done = not t.done } else t)))
      Async.refresh todos.refresh

    add item = do
      Store.updateOptimistic todos.setter (Store.push (item { pending = true }))
      Action.await (save (_ <> [ item ]))
      Async.refresh todos.refresh

    runAction :: forall a. (a -> Action.Action Unit) -> a -> Event.EventFor _ Unit
    runAction act arg = do
      set setError ""
      Action.dispatch task act arg (either (set setError <<< Exception.message) (const (pure unit)))

    onSubmit raw ev = do
      Event.preventDefault ev
      set (bindingSetter draft) ""
      Event.flush
      let trimmed = String.trim raw
      when (trimmed /= "") do
        id <- Event.modifyRef (_ + 1) nextId
        runAction add { id, text: trimmed, done: false, pending: false }

    renderTodo row = pure $
      H.label
        { style:
            { display: "block"
            , opacity: value (focusKey @"pending" row) <#> \p -> if p then "0.5" else "1"
            }
        }
        [ H.input
            { type: InputCheckbox
            , checked: value (focusKey @"done" row)
            , onCheckedChange: Event.handle (value (focusKey @"id" row)) \id _ -> runAction toggle id
            }
        , text " "
        , text (value (focusKey @"text" row))
        ]

  pure $ Control.awaitStore (H.p {} "Loading todos…") todos.store \ready ->
    JSX.fragment
      [ H.form { onSubmit: Event.handle (bindingValue draft) onSubmit }
          [ H.input { name: "text", placeholder: "New todo", bindValue: draft }
          , text " "
          , H.button {} "Add"
          ]
      , Control.forEach (Store.items ready) renderTodo
      , H.label {}
          [ H.input
              { type: InputCheckbox
              , onCheckedChange: Event.handler \checked -> Event.perform (Scope.writeRef checked failNext)
              }
          , text " Fail the next save"
          ]
      , H.p { role: "alert" } errorMsg
      ]

-- endregion

main :: Effect Unit
main = mountAt "app" (Component.element app {})
