// Verbatim from solidjs/solid-site src/components/repl/examples.ts (PROJECTIONS_EXAMPLE)
import { createProjection, createSignal, For } from "solid-js";
import { render } from "@solidjs/web";

const ROWS = Array.from({ length: 1000 }, (_, id) => ({ id, label: `Row ${id}` }));

function App() {
  const [selected, setSelected] = createSignal(0);
  const [checked, setChecked] = createSignal(ROWS.length);

  let previous: number | undefined;
  const selection = createProjection<Record<number, true>>((draft) => {
    const id = selected();
    if (previous !== undefined) delete draft[previous];
    draft[id] = true;
    previous = id;
  }, {});

  let checks = 0;
  const isSelected = (id: number) => {
    checks++;
    return !!selection[id];
  };
  const select = (id: number) => {
    checks = 0;
    setSelected(id);
    setTimeout(() => setChecked(checks));
  };

  return (
    <>
      <p>Rows that re-ran on the last click: {checked()}</p>
      <ul style={{ height: "240px", overflow: "auto", padding: 0 }}>
        <For each={ROWS}>
          {(row) => (
            <li
              style={{ "list-style": "none", cursor: "pointer", "font-weight": isSelected(row.id) ? "bold" : "normal" }}
              onClick={() => select(row.id)}
            >
              {row.label}
            </li>
          )}
        </For>
      </ul>
    </>
  );
}

render(() => <App />, document.getElementById("app")!);
