// Verbatim from solidjs/solid-site src/components/repl/examples.ts (ACTIONS_EXAMPLE)
import { action, createOptimisticStore, createSignal, For, Loading, refresh } from "solid-js";
import { render } from "@solidjs/web";

type Todo = { id: number; text: string; done: boolean; pending?: boolean };

const sleep = (ms: number) => new Promise((resolve) => setTimeout(resolve, ms));

let saved: Todo[] = [
  { id: 1, text: "Read the docs", done: true },
  { id: 2, text: "Try optimistic actions", done: false },
];
let nextId = 3;
const api = {
  failNext: false,
  async list() {
    await sleep(200);
    return structuredClone(saved);
  },
  async save(update: (todos: Todo[]) => Todo[]) {
    await sleep(1000);
    if (api.failNext) {
      api.failNext = false;
      throw new Error("The server rejected that change.");
    }
    saved = update(saved);
  },
};

function App() {
  const [todos, setTodos] = createOptimisticStore<Todo[]>(() => api.list(), []);
  const [error, setError] = createSignal("");

  const toggle = action(function* (id: number) {
    setTodos((draft) => {
      const todo = draft.find((todo) => todo.id === id)!;
      todo.done = !todo.done;
      todo.pending = true;
    });
    yield api.save((list) => list.map((t) => (t.id === id ? { ...t, done: !t.done } : t)));
    refresh(todos);
  });

  const add = action(function* (text: string) {
    const todo = { id: nextId++, text, done: false };
    setTodos((draft) => {
      draft.push({ ...todo, pending: true });
    });
    yield api.save((list) => [...list, todo]);
    refresh(todos);
  });

  const run = (result: Promise<void>) => {
    setError("");
    result.catch((err: Error) => setError(err.message));
  };

  return (
    <Loading fallback={<p>Loading todos…</p>}>
      <form
        onSubmit={(event) => {
          event.preventDefault();
          const input = event.currentTarget.elements.namedItem("text") as HTMLInputElement;
          if (input.value.trim()) run(add(input.value.trim()));
          input.value = "";
        }}
      >
        <input name="text" placeholder="New todo" /> <button>Add</button>
      </form>
      <For each={todos}>
        {(todo) => (
          <label style={{ display: "block", opacity: todo.pending ? 0.5 : 1 }}>
            <input type="checkbox" checked={todo.done} onChange={() => run(toggle(todo.id))} /> {todo.text}
          </label>
        )}
      </For>
      <label>
        <input type="checkbox" onChange={(event) => (api.failNext = event.currentTarget.checked)} /> Fail the next save
      </label>
      <p role="alert">{error()}</p>
    </Loading>
  );
}

render(() => <App />, document.getElementById("app")!);
