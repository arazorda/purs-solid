// Generates 1200x630 Open Graph / X share cards into `site/public/og/*.png`.
// Run with `npm run gen:og` whenever card copy or design changes.
import { globSync, mkdirSync, readFileSync } from "node:fs";
import { fileURLToPath } from "node:url";
import { chromium } from "playwright";

const root = fileURLToPath(new URL(".", import.meta.url));
const outDir = `${root}public/og`;

const token = /("(?:\\.|[^"\\\n])*")|(--.*)|\b(module|import|where|do|let|in|case|of|if|then|else|forall|type|data|newtype|instance|class|derive|as)\b(?!:)|\b([A-Z][\w']*)\b|\b(\d+(?:\.\d+)?)\b/;
const kinds = ["str", "com", "kw", "ty", "num"];

const escapeHtml = (value) =>
  value.replaceAll("&", "&amp;").replaceAll("<", "&lt;").replaceAll(">", "&gt;");

const highlight = (source) => {
  const parts = source.split(token);
  return parts
    .flatMap((value, i) => {
      if (!value) return [];
      const kind = kinds[(i % 6) - 1] ?? "";
      const text = escapeHtml(value);
      return [kind ? `<span class="${kind}">${text}</span>` : text];
    })
    .join("");
};

const sources = globSync(["src/**/*.purs", "../examples/src/**/*.purs"], { cwd: root })
  .map((file) => readFileSync(`${root}${file}`, "utf8"));
const regions = sources.join("\n").matchAll(/^-- region (\S+)\n([^]*?)\n-- endregion$/gm);
const samples = Object.fromEntries(Array.from(regions, ([, name, source]) => [name, source.trim()]));

// Deterministic Sierpinski fractal matching Examples.SolidSite.Sierpinski.
const sierpinskiSvg = () => {
  const dots = [];
  const build = (x, y, size, depth) => {
    const half = size / 2;
    if (depth === 0) {
      dots.push({ x, y });
      return;
    }
    build(x, y - half * 0.866, half, depth - 1);
    build(x - half, y + half * 0.866, half, depth - 1);
    build(x + half, y + half * 0.866, half, depth - 1);
  };
  build(260, 165, 160, 4);
  const highlightIndex = 20;
  const circles = dots
    .map(({ x, y }, i) => {
      const hot = i === highlightIndex;
      const fill = hot ? "#ffeb3b" : "#61dafb";
      const r = hot ? 5.6 : 4.2;
      const opacity = hot ? 1 : 0.92;
      return `<circle cx="${x.toFixed(1)}" cy="${y.toFixed(1)}" r="${r}" fill="${fill}" fill-opacity="${opacity}"/>`;
    })
    .join("");
  return `<svg viewBox="0 0 520 330" width="520" height="330" xmlns="http://www.w3.org/2000/svg">${circles}</svg>`;
};

const codePanel = ({ file, code, footer = "", fontSize = 13.8 }) => `
  <div class="window">
    <div class="window-bar">
      <div class="dots"><span></span><span></span><span></span></div>
      <div class="filename">${escapeHtml(file)}</div>
    </div>
    <pre class="code" style="font-size:${fontSize}px"><code>${highlight(code)}</code></pre>
    ${footer}
  </div>
`;

const statusStrip = (left, right) => `
  <div class="demo-strip">
    <span class="demo-sub">${escapeHtml(left)}</span>
    <span class="demo-live"><span class="live-dot"></span>${escapeHtml(right)}</span>
  </div>
`;

const cards = [
  {
    slug: "home",
    badge: "PureScript × Solid 2",
    eyebrow: "purs-solid.vercel.app",
    title: "Fine-grained reactivity, checked by the compiler.",
    description: "Signals, stores, server rendering and a typed router. Types reject mistakes Solid can only warn about.",
    tags: ["Signals", "Stores", "SSR", "Typed Router"],
    right: codePanel({
      file: "Counter.purs",
      code: samples.counter,
      fontSize: 13.6,
      footer: `
        <div class="demo-strip">
          <span class="demo-btn">+1</span>
          <span class="demo-count">4</span>
          <span class="demo-sub">doubled: 8</span>
          <span class="demo-live"><span class="live-dot"></span>Compiled Solid 2 view</span>
        </div>
      `,
    }),
  },
  {
    slug: "docs",
    badge: "Guide & Reference",
    eyebrow: "purs-solid.vercel.app/docs",
    title: "What the compiler catches.",
    description: "Components, reactivity, stores, async data, typed routing, server rendering and start mode.",
    tags: ["Zero-cost views", "Strict mode", "Start mode"],
    right: `
      <div class="window checks-window">
        <div class="window-bar">
          <div class="dots"><span></span><span></span><span></span></div>
          <div class="filename">Compile-time guarantees</div>
        </div>
        <div class="checks">
          <div class="check-row"><span class="pill">Async</span><span>Reading a loading value before <code>await</code></span></div>
          <div class="check-row"><span class="pill">Setup</span><span>Writing a signal while rendering</span></div>
          <div class="check-row"><span class="pill">Elements</span><span>Unknown prop or wrong attribute type</span></div>
          <div class="check-row"><span class="pill">Routes</span><span>Missing or unknown path parameter</span></div>
          <div class="check-row"><span class="pill">HTML</span><span>Plain string in <code>innerHTML</code> or script</span></div>
        </div>
        <div class="install-bar">
          <span class="prompt">$</span> spago install purs-solid
        </div>
      </div>
    `,
  },
  {
    slug: "examples",
    badge: "6 Live Demos",
    eyebrow: "purs-solid.vercel.app/examples",
    title: "Solid 2’s demos, rebuilt in PureScript.",
    description: "Interactive examples prerendered to static HTML and hydrated in the browser with Solid 2.",
    tags: ["Prerendered", "Hydrated", "Compiled views"],
    right: `
      <div class="bento">
        <div class="bento-card"><div class="bento-title">TodoMVC</div><div class="bento-sub">Optimistic saves & retry</div></div>
        <div class="bento-card"><div class="bento-title">Async selects</div><div class="bento-sub">Dependent async queries</div></div>
        <div class="bento-card"><div class="bento-title">Shopping cart</div><div class="bento-sub">Per-field store updates</div></div>
        <div class="bento-card"><div class="bento-title">Selection</div><div class="bento-sub">2 of 1,000 rows updated</div></div>
        <div class="bento-card"><div class="bento-title">Optimistic actions</div><div class="bento-sub">Automatic rollback</div></div>
        <div class="bento-card accent"><div class="bento-title">Sierpinski triangle</div><div class="bento-sub">729 dots · 60 fps</div></div>
      </div>
    `,
  },
  {
    slug: "examples-todo",
    badge: "Live Example",
    eyebrow: "/examples/todo",
    title: "TodoMVC",
    description: "Optimistic todos over slow storage that fails a third of saves. Failed rows stay with a retry button.",
    tags: ["createAsyncStore", "action", "Update"],
    right: codePanel({
      file: "TodoMVC/Todos.purs",
      fontSize: 13.4,
      code: [
        "run change = launchAff_ $ action do",
        "  update todos.setter $ at @\"list\" $ optimistic change",
        "  outcome <- liftAff $ try $ save change",
        "  liftEffect todos.refresh",
        "",
        "optimistic :: Change -> Update (Array Todo)",
        "optimistic = case _ of",
        "  Add todo ->",
        "    push (toTodo todo) { pending = true }",
        "  Complete done ids ->",
        "    eachWhere (\\{ id } -> Array.elem id ids) $",
        "      at @\"completed\" (set done) <> at @\"pending\" (set true)",
      ].join("\n"),
      footer: statusStrip("Optimistic writes + failure retry", "Interactive demo"),
    }),
  },
  {
    slug: "examples-async",
    badge: "Live Example",
    eyebrow: "/examples/async",
    title: "Async selects",
    description: "The cities depend on the state. Pick another state and the current selection stays until its cities load.",
    tags: ["createAsync", "awaited", "isPending"],
    right: codePanel({
      file: "SolidSite/Async.purs",
      fontSize: 13.4,
      code: [
        "app :: JSX",
        "app = setup do",
        "  states /\\ _ <- createAsync (pure getStates)",
        "  state /\\ setState <- createWritableMemo (first <$> states)",
        "  cities /\\ _ <- createAsync (getCities <$> awaited state)",
        "  city /\\ setCity <- createWritableMemo (first <$> cities)",
        "",
        "  pure $ C.await (H.p {} \"Loading…\") loaded \\view ->",
        "    H.select",
        "      { disabled: isPending (_.cities <$> view)",
        "      , onChange: targetValue >=> set setCity",
        "      } [ C.forEach (_.cities <$> view) (H.option {}) ]",
      ].join("\n"),
      footer: statusStrip("No stale flashes while reloading", "Interactive demo"),
    }),
  },
  {
    slug: "examples-stores",
    badge: "Live Example",
    eyebrow: "/examples/stores",
    title: "Shopping cart",
    description: "A fine-grained store that updates a single text node per change, with composable field updates.",
    tags: ["createStore", "focus", "eachWhere"],
    right: codePanel({
      file: "SolidSite/Stores.purs",
      fontSize: 13.4,
      code: [
        "rows = focus @\"items\" cart",
        "",
        "change row by = do",
        "  id <- get $ value $ focus @\"id\" row",
        "  update setCart $ at @\"items\" $",
        "    eachWhere (\\item -> item.id == id)",
        "      (at @\"qty\" (modify (_ + by)))",
        "    <> filter (\\item -> item.qty > 0)",
        "",
        "cartItem row = H.li {}",
        "  [ text (value (focus @\"name\" row))",
        "  , text (show <$> value (focus @\"qty\" row)) ]",
      ].join("\n"),
      footer: statusStrip("1 text node updated per click", "Interactive demo"),
    }),
  },
  {
    slug: "examples-projections",
    badge: "Live Example",
    eyebrow: "/examples/projections",
    title: "Selection",
    description: "Of 1,000 rows, a click updates only the two whose selection changed via createSelector.",
    tags: ["createSelector", "repeat", "O(1) updates"],
    right: codePanel({
      file: "SolidSite/Projections.purs",
      fontSize: 13.4,
      code: [
        "app :: JSX",
        "app = setup do",
        "  selected /\\ setSelected <- createSignal 0",
        "  isSelected <- createSelector selected",
        "",
        "  let",
        "    row id = H.li",
        "      { style: { \"font-weight\": isSelected id <#> weight }",
        "      , onClick: \\_ -> set setSelected id",
        "      } (\"Row \" <> show id)",
        "",
        "  pure $ H.ul {} [ C.repeat (pure 1000) row ]",
      ].join("\n"),
      footer: statusStrip("Rows re-run on click: 2 of 1,000", "Interactive demo"),
    }),
  },
  {
    slug: "examples-actions",
    badge: "Live Example",
    eyebrow: "/examples/actions",
    title: "Optimistic actions",
    description: "Changes show at once and take a second to save. Failed writes roll back without any undo code.",
    tags: ["action", "createAsyncStore", "Rollback"],
    right: codePanel({
      file: "SolidSite/Actions.purs",
      fontSize: 13.4,
      code: [
        "run optimistic change = launchAff_ do",
        "  set setFailure \"\"",
        "  outcome <- try $ action do",
        "    update todos.setter $ at @\"list\" optimistic",
        "    liftAff $ save change",
        "    liftEffect todos.refresh",
        "  set setFailure $ either message (const \"\") outcome",
        "",
        "toggle id = run",
        "  (eachWhere (\\t -> t.id == id) $",
        "    at @\"done\" (modify not) <> at @\"pending\" (set true))",
        "  (map \\t -> if t.id == id then t { done = not t.done } else t)",
      ].join("\n"),
      footer: statusStrip("Transactional rollback on error", "Interactive demo"),
    }),
  },
  {
    slug: "examples-sierpinski",
    badge: "Live Example",
    eyebrow: "/examples/sierpinski",
    title: "Sierpinski triangle",
    description: "729 dots count together over 364 slow async values, while the triangle keeps moving at 60 fps.",
    tags: ["createAsync", "loading", "suspend"],
    right: `
      <div class="window fractal-window">
        <div class="window-bar">
          <div class="dots"><span></span><span></span><span></span></div>
          <div class="filename">SolidSite/Sierpinski.purs</div>
        </div>
        <div class="fractal-stage">${sierpinskiSvg()}</div>
        ${statusStrip("729 dots · 364 async memos", "60 fps")}
      </div>
    `,
  },
];

const renderCard = ({ badge, eyebrow, title, description, tags, right }) => `<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<style>
  * { box-sizing: border-box; }
  html, body {
    margin: 0;
    width: 1200px;
    height: 630px;
    overflow: hidden;
    background: #0e1116;
    color: #eef2f6;
    font-family: -apple-system, BlinkMacSystemFont, "SF Pro Display", "Segoe UI", Roboto, system-ui, sans-serif;
    -webkit-font-smoothing: antialiased;
  }
  .card {
    position: relative;
    width: 1200px;
    height: 630px;
    padding: 46px 56px 48px;
    display: flex;
    flex-direction: column;
    justify-content: space-between;
    background:
      radial-gradient(680px 420px at 88% 12%, rgba(110, 168, 236, 0.16), transparent 65%),
      radial-gradient(540px 380px at 8% 92%, rgba(44, 95, 158, 0.18), transparent 65%),
      radial-gradient(rgba(255, 255, 255, 0.045) 1px, transparent 1px),
      #0e1116;
    background-size: auto, auto, 24px 24px, auto;
  }
  .card::after {
    content: "";
    position: absolute;
    inset: 14px;
    border: 1px solid rgba(255, 255, 255, 0.06);
    border-radius: 18px;
    pointer-events: none;
  }
  .top {
    display: flex;
    align-items: center;
    justify-content: space-between;
    z-index: 1;
  }
  .brand {
    display: flex;
    align-items: center;
    gap: 14px;
  }
  .mark {
    display: grid;
    place-items: center;
    width: 42px;
    height: 42px;
    border-radius: 11px;
    background: linear-gradient(145deg, #3c78c2, #25528a);
    color: #ffffff;
    font: 700 24px ui-monospace, "SF Mono", Menlo, Consolas, monospace;
    box-shadow: 0 8px 24px rgba(44, 95, 158, 0.38), inset 0 1px 0 rgba(255, 255, 255, 0.25);
  }
  .wordmark {
    font-size: 24px;
    font-weight: 700;
    letter-spacing: -0.02em;
    color: #eef2f6;
  }
  .badge {
    padding: 8px 16px;
    border-radius: 999px;
    border: 1px solid rgba(110, 168, 236, 0.3);
    background: rgba(23, 38, 58, 0.72);
    color: #9dc5f4;
    font-size: 15px;
    font-weight: 600;
    letter-spacing: 0.01em;
  }
  .main {
    display: grid;
    grid-template-columns: 452px minmax(0, 1fr);
    gap: 38px;
    align-items: center;
    flex: 1;
    margin-top: 22px;
    z-index: 1;
  }
  .main > div {
    min-width: 0;
  }
  .copy {
    display: flex;
    flex-direction: column;
    gap: 18px;
  }
  .eyebrow {
    font-family: ui-monospace, "SF Mono", Menlo, Consolas, monospace;
    font-size: 15px;
    font-weight: 600;
    color: #6ea8ec;
    letter-spacing: 0.01em;
  }
  h1 {
    margin: 0;
    font-size: 46px;
    line-height: 1.09;
    letter-spacing: -0.032em;
    font-weight: 750;
    color: #f4f7fb;
    text-wrap: balance;
  }
  .desc {
    margin: 0;
    font-size: 20px;
    line-height: 1.48;
    color: #9ba6b5;
  }
  .tags {
    display: flex;
    flex-wrap: wrap;
    gap: 10px;
    margin-top: 8px;
  }
  .tag {
    padding: 6px 13px;
    border-radius: 8px;
    border: 1px solid #262e39;
    background: rgba(21, 26, 33, 0.9);
    color: #c5ceda;
    font-family: ui-monospace, "SF Mono", Menlo, Consolas, monospace;
    font-size: 13.5px;
    font-weight: 500;
  }
  .window {
    display: flex;
    flex-direction: column;
    border-radius: 14px;
    border: 1px solid #28313d;
    background: #131820;
    box-shadow: 0 22px 54px rgba(0, 0, 0, 0.5), inset 0 1px 0 rgba(255, 255, 255, 0.05);
    overflow: hidden;
  }
  .window-bar {
    display: flex;
    align-items: center;
    justify-content: space-between;
    padding: 12px 16px;
    border-bottom: 1px solid #222933;
    background: #171d26;
  }
  .dots {
    display: flex;
    gap: 7px;
  }
  .dots span {
    width: 10px;
    height: 10px;
    border-radius: 50%;
    background: #2f3946;
  }
  .filename {
    font-family: ui-monospace, "SF Mono", Menlo, Consolas, monospace;
    font-size: 13px;
    color: #8f9ba9;
  }
  .code {
    margin: 0;
    padding: 18px 20px;
    font-family: ui-monospace, "SF Mono", Menlo, Consolas, monospace;
    line-height: 1.54;
    color: #dfe6ef;
    white-space: pre;
    overflow: hidden;
  }
  .kw { color: #c99bf0; }
  .str { color: #7dd3a0; }
  .com { color: #7d8793; }
  .ty { color: #7fb6f2; }
  .num { color: #f0a868; }
  .demo-strip {
    display: flex;
    align-items: center;
    gap: 14px;
    padding: 13px 20px;
    border-top: 1px solid #222933;
    background: #161c25;
    font-variant-numeric: tabular-nums;
  }
  .demo-btn {
    padding: 5px 14px;
    border-radius: 8px;
    background: #6ea8ec;
    color: #091728;
    font-weight: 700;
    font-size: 15px;
  }
  .demo-count {
    font-size: 22px;
    font-weight: 700;
    color: #f4f7fb;
  }
  .demo-sub {
    font-size: 13.5px;
    color: #98a2ae;
    font-family: ui-monospace, "SF Mono", Menlo, Consolas, monospace;
  }
  .demo-live {
    margin-left: auto;
    display: flex;
    align-items: center;
    gap: 8px;
    font-size: 13px;
    color: #8fbdf3;
    font-weight: 600;
  }
  .live-dot {
    width: 8px;
    height: 8px;
    border-radius: 50%;
    background: #7dd3a0;
    box-shadow: 0 0 10px rgba(125, 211, 160, 0.7);
  }
  .checks {
    display: flex;
    flex-direction: column;
    padding: 14px 18px;
    gap: 12px;
  }
  .check-row {
    display: flex;
    align-items: center;
    gap: 14px;
    padding: 11px 14px;
    border-radius: 10px;
    border: 1px solid #232b35;
    background: #10141b;
    font-size: 15.5px;
    color: #d6dde6;
  }
  .check-row code {
    padding: 2px 6px;
    border-radius: 5px;
    background: #1a222d;
    color: #7fb6f2;
    font-family: ui-monospace, "SF Mono", Menlo, Consolas, monospace;
    font-size: 14px;
  }
  .pill {
    min-width: 92px;
    text-align: center;
    padding: 4px 10px;
    border-radius: 7px;
    background: rgba(110, 168, 236, 0.14);
    border: 1px solid rgba(110, 168, 236, 0.28);
    color: #8fbdf3;
    font-family: ui-monospace, "SF Mono", Menlo, Consolas, monospace;
    font-size: 13px;
    font-weight: 600;
  }
  .install-bar {
    padding: 14px 20px;
    border-top: 1px solid #222933;
    background: #171d26;
    font-family: ui-monospace, "SF Mono", Menlo, Consolas, monospace;
    font-size: 15px;
    color: #dce4ee;
  }
  .prompt {
    color: #6ea8ec;
    margin-right: 8px;
    font-weight: 700;
  }
  .bento {
    display: grid;
    grid-template-columns: repeat(2, minmax(0, 1fr));
    gap: 14px;
  }
  .bento-card {
    padding: 20px 22px;
    border-radius: 13px;
    border: 1px solid #262f3b;
    background: #141922;
    box-shadow: 0 12px 30px rgba(0, 0, 0, 0.35), inset 0 1px 0 rgba(255, 255, 255, 0.04);
    display: flex;
    flex-direction: column;
    gap: 6px;
  }
  .bento-card.accent {
    border-color: rgba(110, 168, 236, 0.42);
    background: linear-gradient(155deg, rgba(28, 48, 74, 0.9), #141922);
  }
  .bento-title {
    font-size: 20px;
    font-weight: 700;
    letter-spacing: -0.02em;
    color: #f0f4f9;
  }
  .bento-sub {
    font-size: 14.5px;
    color: #8f9ba9;
    font-family: ui-monospace, "SF Mono", Menlo, Consolas, monospace;
  }
  .fractal-stage {
    display: grid;
    place-items: center;
    padding: 8px 16px;
    background: radial-gradient(360px 240px at 50% 55%, rgba(97, 218, 251, 0.09), transparent 70%), #10151d;
  }
</style>
</head>
<body>
  <div class="card">
    <div class="top">
      <div class="brand">
        <div class="mark">λ</div>
        <div class="wordmark">purs-solid</div>
      </div>
      <div class="badge">${escapeHtml(badge)}</div>
    </div>
    <div class="main">
      <div class="copy">
        <div class="eyebrow">${escapeHtml(eyebrow)}</div>
        <h1>${escapeHtml(title)}</h1>
        <p class="desc">${escapeHtml(description)}</p>
        <div class="tags">${tags.map((t) => `<span class="tag">${escapeHtml(t)}</span>`).join("")}</div>
      </div>
      <div>${right}</div>
    </div>
  </div>
</body>
</html>`;

mkdirSync(outDir, { recursive: true });
const browser = await chromium.launch();
try {
  const page = await browser.newPage({ viewport: { width: 1200, height: 630 }, deviceScaleFactor: 1 });
  for (const card of cards) {
    await page.setContent(renderCard(card), { waitUntil: "load" });
    const path = `${outDir}/${card.slug}.png`;
    await page.screenshot({ path, type: "png" });
    console.log(`wrote site/public/og/${card.slug}.png`);
  }
} finally {
  await browser.close();
}
