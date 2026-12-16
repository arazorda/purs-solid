// Verbatim from solidjs/solid-site src/components/repl/examples.ts (STORES_EXAMPLE)
import { createMemo, createStore, For } from "solid-js";
import { render } from "@solidjs/web";

type Item = { id: number; name: string; price: number; qty: number };

function App() {
  const [cart, setCart] = createStore<{ items: Item[] }>({
    items: [
      { id: 1, name: "Stickers", price: 3, qty: 2 },
      { id: 2, name: "T-shirt", price: 25, qty: 1 },
    ],
  });
  const total = createMemo(() => cart.items.reduce((sum, item) => sum + item.price * item.qty, 0));
  let nextId = 3;

  const change = (id: number, by: number) =>
    setCart((draft) => {
      const index = draft.items.findIndex((item) => item.id === id);
      draft.items[index].qty += by;
      if (draft.items[index].qty === 0) draft.items.splice(index, 1);
    });

  const addMug = () =>
    setCart((draft) => {
      draft.items.push({ id: nextId, name: `Mug #${nextId++}`, price: 12, qty: 1 });
    });

  return (
    <>
      <ul>
        <For each={cart.items} fallback={<li>Your cart is empty.</li>}>
          {(item) => (
            <li>
              {item.name}: {item.qty} × ${item.price}{" "}
              <button onClick={() => change(item.id, 1)}>+</button>
              <button onClick={() => change(item.id, -1)}>−</button>
            </li>
          )}
        </For>
      </ul>
      <button onClick={addMug}>Add a mug</button>
      <p>Total: ${total()}</p>
    </>
  );
}

render(() => <App />, document.getElementById("app")!);
