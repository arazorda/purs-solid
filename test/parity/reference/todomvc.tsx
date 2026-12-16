// Adapted verbatim from solidjs/solid examples/todos/src/{api,filter,todos,app,main}.ts(x) (mounted at #app)
import { action, createContext, createOptimisticStore, createSignal, Errored, For, Loading, onSettled, refresh, Show, useContext } from "solid-js";
import { render } from "@solidjs/web";

interface ServerTodo {
  id: string;
  title: string;
  completed: boolean;
}

const delay = <T,>(payload: T, time: number) =>
  new Promise<T>((res) => setTimeout(res, time, payload));

const reject = (time: number) =>
  new Promise((_, rej) => setTimeout(rej, time, "Failed to Save"));

const getStoredTodos = (): ServerTodo[] =>
  JSON.parse(localStorage.getItem("TODOS") || "[]");

const saveStoredTodos = (todos: ServerTodo[]) => {
  if (Math.random() < 0.33) return reject(400);
  localStorage.setItem("TODOS", JSON.stringify(todos));
  return delay(undefined, 400);
};

const api = {
  getTodos() {
    return delay(getStoredTodos(), 400);
  },
  async addTodo(todo: ServerTodo) {
    const newTodo = { ...todo };
    const todos = getStoredTodos();
    const index = todos.findIndex((t) => t.id > newTodo.id);
    if (index > -1) todos.splice(index, 0, newTodo);
    else todos.push(newTodo);
    await saveStoredTodos(todos);
    return newTodo;
  },
  async removeTodo(todoId: string) {
    return saveStoredTodos(getStoredTodos().filter((t) => t.id !== todoId));
  },
  async toggleTodo(todoId: string, completed: boolean) {
    let found: ServerTodo | undefined;
    const todos = getStoredTodos().map((t) => {
      if (t.id !== todoId) return t;
      return (found = { ...t, completed });
    });
    if (!found) return reject(400);
    await saveStoredTodos(todos);
    return found;
  },
  async toggleAll(ids: string[], completed: boolean) {
    const set = new Set(ids);
    const todos = getStoredTodos().map((t) => (set.has(t.id) ? { ...t, completed } : t));
    return saveStoredTodos(todos);
  },
  async clearCompleted(ids: string[]) {
    const set = new Set(ids);
    return saveStoredTodos(getStoredTodos().filter((t) => !set.has(t.id)));
  },
};

type Filter = "all" | "active" | "completed";

function parseHash(hash: string): Filter {
  if (hash === "#/active") return "active";
  if (hash === "#/completed") return "completed";
  return "all";
}

function createHashFilter(): () => Filter {
  const [filter, setFilter] = createSignal<Filter>(parseHash(location.hash));
  onSettled(() => {
    const onChange = () => setFilter(parseHash(location.hash));
    window.addEventListener("hashchange", onChange);
    return () => window.removeEventListener("hashchange", onChange);
  });
  return filter;
}

type TodoError = {
  type: "addTodo" | "removeTodo" | "toggleTodo";
  args: any[];
};

interface Todo extends ServerTodo {
  pending?: boolean;
  error?: TodoError;
}

function applyErrors(todos: Todo[], errors: Record<string, TodoError>) {
  for (const key in errors) {
    const error = errors[key];
    switch (error.type) {
      case "addTodo": {
        const newTodo: Todo = { ...error.args[0], error };
        const index = todos.findIndex((t) => t.id > newTodo.id);
        if (index > -1) todos.splice(index, 0, newTodo);
        else todos.push(newTodo);
        break;
      }
      case "removeTodo":
      case "toggleTodo": {
        const todo = todos.find((t) => t.id === error.args[0]);
        if (todo) todo.error = error;
        break;
      }
    }
  }
}

function createTodos() {
  const Errors: Record<string, TodoError> = {};

  const [todos, setTodos] = createOptimisticStore<Todo[]>(async () => {
    const list: Todo[] = await api.getTodos();
    applyErrors(list, Errors);
    return list;
  }, []);

  const actions = {
    addTodo: action(function* (todo: ServerTodo) {
      setTodos((t) => {
        const old = t.find((x) => x.id === todo.id);
        if (old) old.pending = true;
        else t.push({ ...todo, pending: true });
      });
      try {
        yield api.addTodo(todo);
        delete Errors[todo.id];
      } catch {
        Errors[todo.id] ||= { type: "addTodo", args: [todo] };
      }
      refresh(todos);
    }),
    removeTodo: action(function* (id: string) {
      setTodos((t) => t.filter((todo) => todo.id !== id));
      try {
        yield api.removeTodo(id);
        delete Errors[id];
      } catch {
        Errors[id] ||= { type: "removeTodo", args: [id] };
      }
      refresh(todos);
    }),
    toggleTodo: action(function* (id: string, completed: boolean) {
      setTodos((t) => {
        const todo = t.find((x) => x.id === id);
        if (todo) {
          todo.completed = completed;
          todo.pending = true;
        }
      });
      try {
        yield api.toggleTodo(id, completed);
        delete Errors[id];
      } catch {
        Errors[id] ||= { type: "toggleTodo", args: [id, completed] };
      }
      refresh(todos);
    }),
    toggleAll: action(function* (completed: boolean) {
      const ids = todos.filter((t) => t.completed !== completed).map((t) => t.id);
      const set = new Set(ids);
      setTodos((t) => {
        t.forEach((todo) => {
          if (set.has(todo.id)) {
            todo.completed = completed;
            todo.pending = true;
          }
        });
      });
      try {
        yield api.toggleAll(ids, completed);
        ids.forEach((id) => delete Errors[id]);
      } catch {
        ids.forEach((id) => {
          Errors[id] ||= { type: "toggleTodo", args: [id, completed] };
        });
      }
      refresh(todos);
    }),
    clearCompleted: action(function* () {
      const ids = todos.filter((t) => t.completed).map((t) => t.id);
      setTodos((t) => t.filter((todo) => !todo.completed));
      try {
        yield api.clearCompleted(ids);
        ids.forEach((id) => delete Errors[id]);
      } catch {
        ids.forEach((id) => {
          Errors[id] ||= { type: "removeTodo", args: [id] };
        });
      }
      refresh(todos);
    }),
    retryTodo(todo: Todo): Promise<void> {
      if (!todo.error) return Promise.resolve();
      return (actions[todo.error.type] as any)(...todo.error.args);
    },
  };

  return [todos, actions] as const;
}

const TodosContext = createContext<ReturnType<typeof createTodos>>();

function Header() {
  const [, { addTodo }] = useContext(TodosContext)!;
  return (
    <header class="header">
      <h1>todos</h1>
      <input
        class="new-todo"
        placeholder="What needs to be done?"
        autofocus
        onKeyDown={(e) => {
          if (e.key !== "Enter") return;
          const title = e.currentTarget.value.trim();
          if (!title) return;
          const id = `${Date.now()}-${Math.random().toString(36).slice(2, 7)}`;
          addTodo({ id, title, completed: false });
          e.currentTarget.value = "";
        }}
      />
    </header>
  );
}

function TodoItem(props: { todo: Todo }) {
  const [, { toggleTodo, removeTodo, retryTodo }] = useContext(TodosContext)!;
  return (
    <li
      class={[
        "todo",
        {
          completed: props.todo.completed,
          pending: !!props.todo.pending,
          errored: !!props.todo.error,
        },
      ]}
    >
      <div class="view">
        <input
          class="toggle"
          type="checkbox"
          checked={props.todo.completed}
          onChange={(e) => toggleTodo(props.todo.id, e.currentTarget.checked)}
        />
        <label>{props.todo.title}</label>
        <Show when={props.todo.error}>
          {(error) => (
            <button
              class="retry"
              title={`Retry ${error().type}`}
              onClick={() => retryTodo(props.todo)}
            />
          )}
        </Show>
        <button class="destroy" onClick={() => removeTodo(props.todo.id)} />
      </div>
    </li>
  );
}

function MainSection(props: { filter: Filter }) {
  const [todos, { toggleAll }] = useContext(TodosContext)!;
  const filtered = () => {
    const f = props.filter;
    if (f === "active") return todos.filter((x) => !x.completed);
    if (f === "completed") return todos.filter((x) => x.completed);
    return todos;
  };
  const allCompleted = () => todos.length > 0 && todos.every((x) => x.completed);
  return (
    <Show when={todos.length > 0}>
      <section class="main">
        <input
          id="toggle-all"
          class="toggle-all"
          type="checkbox"
          checked={allCompleted()}
          onChange={() => toggleAll(!allCompleted())}
        />
        <label for="toggle-all">Mark all as complete</label>
        <ul class="todo-list">
          <For each={filtered()}>{(todo) => <TodoItem todo={todo} />}</For>
        </ul>
      </section>
    </Show>
  );
}

function Footer(props: { filter: Filter }) {
  const [todos, { clearCompleted }] = useContext(TodosContext)!;
  const remaining = () => todos.filter((x) => !x.completed).length;
  const completed = () => todos.length - remaining();
  return (
    <Show when={todos.length > 0}>
      <footer class="footer">
        <span class="todo-count">
          <strong>{remaining()}</strong> {remaining() === 1 ? "item" : "items"} left
        </span>
        <ul class="filters">
          <li>
            <a href="#/" class={{ selected: props.filter === "all" }}>
              All
            </a>
          </li>
          <li>
            <a href="#/active" class={{ selected: props.filter === "active" }}>
              Active
            </a>
          </li>
          <li>
            <a href="#/completed" class={{ selected: props.filter === "completed" }}>
              Completed
            </a>
          </li>
        </ul>
        <Show when={completed() > 0}>
          <button class="clear-completed" onClick={clearCompleted}>
            Clear completed
          </button>
        </Show>
      </footer>
    </Show>
  );
}

function App() {
  const filter = createHashFilter();
  return (
    <Errored
      fallback={(err, reset) => (
        <div class="app-error">
          <p>Something went wrong: {String(err())}</p>
          <button onClick={reset}>Reset</button>
        </div>
      )}
    >
      <TodosContext value={createTodos()}>
        <section class="todoapp">
          <Header />
          <Loading fallback={<p class="loading">Loading…</p>}>
            <MainSection filter={filter()} />
            <Footer filter={filter()} />
          </Loading>
        </section>
      </TodosContext>
    </Errored>
  );
}

render(() => <App />, document.getElementById("app")!);
