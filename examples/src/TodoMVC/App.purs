-- | UI components for TodoMVC: Header, TodoItem, MainSection, Footer, and App.
module Examples.TodoMVC.App
  ( todoApp
  ) where

import Prelude

import DOM.HTML.Indexed.InputType (InputType(..))
import Data.Array as Array
import Data.Foldable (all)
import Data.Maybe (isJust)
import Data.String as String
import Effect.Exception (message)
import Examples.TodoMVC.Filter (Filter(..), createHashFilter, visibleIn)
import Examples.TodoMVC.Todos (Todo, TodoActions, createTodos, errorLabel)
import Solid.Component as Component
import Solid.Control as Control
import Solid.DOM.HTML as H
import Solid.Event as Event
import Solid.JSX (JSX, text)
import Solid.JSX as JSX
import Solid.Reactivity (createMemo, deriveMemo)
import Solid.Refined (urlOrHash)
import Solid.Signal (Accessor, bindingSetter, bindingValue, createBinding, set)
import Solid.Store (Store, focusKey, value)
import Solid.Store as Store
import Web.UIEvent.KeyboardEvent as KeyboardEvent

header :: Component.Component { onAdd :: String -> Event.Event Unit }
header = Component.scoped \{ onAdd } -> do
  draft <- createBinding ""
  let
    onKeyDown raw event = case KeyboardEvent.key event of
      "Enter" -> do
        let title = String.trim raw
        when (title /= "") do
          set (bindingSetter draft) ""
          Event.flush
          Event.lift (onAdd title)
      _ -> pure unit

  pure $ H.header { class: "header" }
    [ H.h1 {} "todos"
    , H.input
        { class: "new-todo"
        , placeholder: "What needs to be done?"
        , autofocus: true
        , bindValue: draft
        , onKeyDown: Event.handle (bindingValue draft) onKeyDown
        }
    ]

todoItem
  :: Accessor Filter
  -> TodoActions
  -> Store Todo
  -> JSX
todoItem filter actions row =
  let
    todo = value row
    completed = value (focusKey @"completed" row)
    pending = value (focusKey @"pending" row)
    err = value (focusKey @"error" row)
    visible = visibleIn <$> filter <*> todo
  in
    Control.when visible $
      H.li
        { class:
            { todo: true
            , completed
            , pending
            , errored: isJust <$> err
            }
        }
        [ H.div { class: "view" }
            [ H.input
                { class: "toggle"
                , type: InputCheckbox
                , checked: completed
                , onCheckedChange: Event.handle (value (focusKey @"id" row)) \id next ->
                    actions.toggleTodo id next
                }
            , H.label {} (value (focusKey @"title" row))
            , Control.showMaybe err \activeErr -> pure $
                H.button
                  { class: "retry"
                  , title: (\e -> "Retry " <> errorLabel e) <$> activeErr
                  , onClick: Event.handle activeErr \e _ -> actions.retryTodo e
                  }
                  []
            , H.button
                { class: "destroy"
                , onClick: Event.handle (value (focusKey @"id" row)) \id _ -> actions.removeTodo id
                }
                []
            ]
        ]

mainSection
  :: Component.Component
       { ready :: Store (Array Todo)
       , filter :: Accessor Filter
       , actions :: TodoActions
       }
mainSection = Component.scoped \{ ready, filter, actions } -> do
  let
    list = value ready
    rows = Store.items ready
  hasTodos <- createMemo ((not <<< Array.null) <$> list)
  allCompleted <- createMemo $ list <#> \xs -> not (Array.null xs) && all _.completed xs
  let
    toggleAllInput :: Accessor { ids :: Array String, completed :: Boolean }
    toggleAllInput = list <#> \xs ->
      let
        target = not (not (Array.null xs) && all _.completed xs)
      in
        { ids: map _.id (Array.filter (\t -> t.completed /= target) xs), completed: target }

  pure $ Control.whenMemo hasTodos $
    H.section { class: "main" }
      [ H.input
          { id: "toggle-all"
          , class: "toggle-all"
          , type: InputCheckbox
          , checked: allCompleted
          , onCheckedChange: Event.handle toggleAllInput \{ ids, completed } _ ->
              Event.lift (actions.toggleAll ids completed)
          }
      , H.label { for: "toggle-all" } "Mark all as complete"
      , H.ul { class: "todo-list" } [ Control.forEach rows (pure <<< todoItem filter actions) ]
      ]

footer
  :: Component.Component
       { ready :: Store (Array Todo)
       , filter :: Accessor Filter
       , actions :: TodoActions
       }
footer = Component.scoped \{ ready, filter, actions } -> do
  let list = value ready
  hasTodos <- createMemo ((not <<< Array.null) <$> list)
  remaining <- createMemo (Array.length <<< Array.filter (not <<< _.completed) <$> list)
  completedCount <- createMemo (Array.length <<< Array.filter _.completed <$> list)
  hasCompleted <- deriveMemo ((_ > 0) <$> completedCount)
  let
    completedIds :: Accessor (Array String)
    completedIds = map _.id <<< Array.filter _.completed <$> list

    filterLink label target which =
      H.li {}
        [ H.a
            { href: urlOrHash target
            , class: { selected: (_ == which) <$> filter }
            }
            label
        ]

  pure $ Control.whenMemo hasTodos $
    H.footer { class: "footer" }
      [ H.span { class: "todo-count" }
          [ H.strong {} (show <$> remaining)
          , text (remaining <#> \n -> if n == 1 then " item left" else " items left")
          ]
      , H.ul { class: "filters" }
          [ filterLink "All" "#/" All
          , filterLink "Active" "#/active" Active
          , filterLink "Completed" "#/completed" Completed
          ]
      , Control.whenMemo hasCompleted $
          H.button
            { class: "clear-completed"
            , onClick: Event.handle completedIds \ids _ -> Event.lift (actions.clearCompleted ids)
            }
            "Clear completed"
      ]

todoApp :: Component.Component {}
todoApp = Component.scoped \_ -> do
  filter <- createHashFilter
  todos <- createTodos
  pure $
    Control.errored
      ( \err reset -> pure $
          H.div { class: "app-error" }
            [ H.p {} (("Something went wrong: " <> _) <<< message <$> err)
            , H.button { onClick: Event.handler \_ -> reset } "Reset"
            ]
      )
      ( H.section { class: "todoapp" }
          [ Component.element header { onAdd: todos.actions.addTodo }
          , Control.awaitStore (H.p { class: "loading" } "Loading…") todos.store \ready ->
              JSX.fragment
                [ Component.element mainSection { ready, filter, actions: todos.actions }
                , Component.element footer { ready, filter, actions: todos.actions }
                ]
          ]
      )
