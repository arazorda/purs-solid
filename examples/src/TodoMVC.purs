module Examples.TodoMVC
  ( todoApp
  , main
  ) where

import Prelude

import DOM.HTML.Indexed.InputType (InputType(..))
import Data.Array as Array
import Data.Foldable (all, for_, maximum)
import Data.Maybe (isJust, maybe)
import Data.String as String
import Data.Tuple.Nested ((/\))
import Effect (Effect)
import Effect.Exception (message)
import Examples.TodoMVC.Api (Change(..))
import Examples.TodoMVC.Todos (Todo, Todos, createTodos)
import Solid.Component (setup)
import Solid.Control as C
import Solid.DOM (targetValue)
import Solid.DOM.HTML as H
import Solid.JSX (JSX, fragment, text)
import Solid.Reactivity (createMemo, flush)
import Solid.Setup (Setup, onSettled)
import Solid.Signal (Accessor, createSignal, get, set)
import Solid.Store (Store, focus, items, value)
import Solid.Web (mount)
import Web.Event.EventTarget (addEventListener, eventListener, removeEventListener)
import Web.HTML (window)
import Web.HTML.Event.HashChangeEvent.EventTypes (hashchange)
import Web.HTML.Location (hash)
import Web.HTML.Window (location, toEventTarget)
import Web.UIEvent.KeyboardEvent as KeyboardEvent

data Filter = All | Active | Completed

derive instance Eq Filter

filterFromHash :: Setup (Accessor Filter)
filterFromHash = do
  filter /\ setFilter <- createSignal All
  onSettled do
    target <- toEventTarget <$> window
    let
      read = window >>= location >>= hash >>= \current -> set setFilter case current of
        "#/active" -> Active
        "#/completed" -> Completed
        _ -> All
    listener <- eventListener \_ -> read
    read
    addEventListener hashchange listener false target
    pure $ removeEventListener hashchange listener false target
  pure filter

todoApp :: JSX
todoApp = setup do
  filter <- filterFromHash
  { store, run } <- createTodos
  pure $ C.errored failure $ H.section { class: "todoapp" }
    [ C.awaitStore (H.p { class: "loading" } "Loading…") store (todoList filter run) ]
  where
  failure err reset = H.div { class: "app-error" }
    [ H.p {} (append "Something went wrong: " <<< message <$> err)
    , H.button { onClick: \_ -> reset } "Reset"
    ]

todoList :: Accessor Filter -> (Change -> Effect Unit) -> Store Todos -> JSX
todoList filter run store = setup do
  draft /\ setDraft <- createSignal ""
  let
    rows = focus @"list" store
    todos = value rows
    idsWhere completed = map _.id <<< Array.filter (\todo -> todo.completed == completed) <$> get todos

    add = do
      title <- String.trim <$> get draft
      list <- get todos
      when (title /= "") do
        set setDraft ""
        flush -- Or the action that follows would hold this write back.
        run $ Add { id: maybe 1 (_ + 1) (maximum (_.id <$> list)), title, completed: false }

    toggleAll = do
      active <- idsWhere false
      done <- idsWhere true
      run if Array.null active then Complete false done else Complete true active

    filterLink label href which = H.li {} [ H.a { href, class: { selected: (_ == which) <$> filter } } label ]

  hasTodos <- createMemo $ not <<< Array.null <$> todos
  remaining <- createMemo $ Array.length <<< Array.filter (not <<< _.completed) <$> todos

  pure $ fragment
    [ H.header { class: "header" }
        [ H.h1 {} "todos"
        , H.input
            { class: "new-todo"
            , placeholder: "What needs to be done?"
            , autofocus: true
            , value: draft
            , onInput: targetValue >=> set setDraft
            , onKeyDown: \event -> when (KeyboardEvent.key event == "Enter") add
            }
        ]
    , C.when hasTodos $ fragment
        [ H.section { class: "main" }
            [ H.input { id: "toggle-all", class: "toggle-all", type: InputCheckbox, checked: all _.completed <$> todos, onChange: \_ -> toggleAll }
            , H.label { for: "toggle-all" } "Mark all as complete"
            , H.ul { class: "todo-list" } [ C.forEach (items rows) (todoItem filter run) ]
            ]
        , H.footer { class: "footer" }
            [ H.span { class: "todo-count" }
                [ H.strong {} (show <$> remaining)
                , text (remaining <#> \n -> if n == 1 then " item left" else " items left")
                ]
            , H.ul { class: "filters" }
                [ filterLink "All" "#/" All
                , filterLink "Active" "#/active" Active
                , filterLink "Completed" "#/completed" Completed
                ]
            , C.when (Array.any _.completed <$> todos) $
                H.button { class: "clear-completed", onClick: \_ -> idsWhere true >>= run <<< Remove } "Clear completed"
            ]
        ]
    ]

todoItem :: Accessor Filter -> (Change -> Effect Unit) -> Store Todo -> JSX
todoItem filter run row = C.when (visible <$> filter <*> completed) $
  H.li { class: { todo: true, completed, pending: value (focus @"pending" row), errored: isJust <$> failed } }
    [ H.div { class: "view" }
        [ H.input
            { class: "toggle"
            , type: InputCheckbox
            , checked: completed
            , onChange: \_ -> do
                done <- get completed
                withId \id -> Complete (not done) [ id ]
            }
        , H.label {} (value (focus @"title" row))
        , C.when (isJust <$> failed) $
            H.button { class: "retry", title: "Try again", onClick: \_ -> get failed >>= flip for_ run } []
        , H.button { class: "destroy", onClick: \_ -> withId \id -> Remove [ id ] } []
        ]
    ]
  where
  completed = value (focus @"completed" row)
  failed = value (focus @"failed" row)
  withId change = get (value (focus @"id" row)) >>= run <<< change
  visible = case _ of
    All -> const true
    Active -> not
    Completed -> identity

main :: Effect Unit
main = mount todoApp
