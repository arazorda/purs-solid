// Head-to-head parity tests between Solid 2.0's official solidjs.com homepage
// examples (compiled with @solidjs/vite-plugin) and purs-solid's PureScript
// rebuilds (both runtime and compiled views).
import { readFileSync } from "node:fs";
import { join } from "node:path";
import { env } from "node:process";
import { checks, launch, rootDir, run, serve, watchProblems } from "../support.mjs";

const { expect, report } = checks("parity");
const examples = ["async", "stores", "projections", "actions", "sierpinski", "todomvc"];
const variants = ["solid-tsx", "purs-runtime", "purs-compiled"];

const htmlPage = (script) =>
  `<!doctype html><html><head><meta charset="utf-8"></head><body><div id="app"></div><script type="module" src="${script}"></script></body></html>`;

// Normalized DOM snapshot: sorted attributes & style declarations, merged text,
// plus live form-control values/checked states so uncontrolled inputs match too.
const snapshotDom = (tab) =>
  tab.evaluate(() => {
    const normalizeStyle = (raw) =>
      raw
        .split(";")
        .map((d) => d.trim())
        .filter(Boolean)
        .map((d) => {
          const idx = d.indexOf(":");
          if (idx === -1) return d;
          const k = d.slice(0, idx).trim();
          let v = d.slice(idx + 1).trim();
          if (v === "0px") v = "0";
          return `${k}: ${v}`;
        })
        .sort()
        .join("; ");
    const normalizeAttr = (a) =>
      a.name === "style" ? normalizeStyle(a.value)
      : a.name === "class" ? a.value.split(/\s+/).filter(Boolean).sort().join(" ")
      : a.value;
    const walk = (node) => {
      if (node.nodeType === 3) return node.nodeValue;
      if (node.nodeType !== 1) return "";
      const attrs = [...node.attributes]
        .filter((a) => a.name !== "value")
        .map((a) => `${a.name}=${JSON.stringify(normalizeAttr(a))}`)
        .sort()
        .join(" ");
      const children = [...node.childNodes].map(walk).join("");
      return `<${node.localName}${attrs ? " " + attrs : ""}>${children}</${node.localName}>`;
    };
    const root = document.getElementById("app");
    const inputs = [...root.querySelectorAll("input, select")].map((el) =>
      el.tagName === "INPUT" && el.type === "checkbox"
        ? { tag: "checkbox", checked: el.checked, disabled: el.disabled }
        : { tag: el.localName, value: el.value, disabled: el.disabled }
    );
    return { html: walk(root), inputs };
  });

const diff = (actual, expected) => {
  const [a, e] = [JSON.stringify(actual), JSON.stringify(expected)];
  if (a === e) return null;
  let at = 0;
  while (a[at] === e[at]) at += 1;
  return { expected: e.slice(Math.max(0, at - 60), at + 60), got: a.slice(Math.max(0, at - 60), at + 60) };
};

// Build every (example, variant) bundle.
const bundles = {};
for (const example of examples) {
  bundles[example] = {};
  for (const variant of variants) {
    env.PARITY_EXAMPLE = example;
    env.PARITY_VARIANT = variant;
    run("vite", ["build", "--config", join(rootDir, "test", "parity", "vite.config.mjs")]);
    const file = join(rootDir, "dist", "parity", example, variant, "app.js");
    bundles[example][variant] = file;
    if (variant === "purs-compiled") {
      const code = readFileSync(file, "utf8");
      expect(`${example}: purs-compiled emits Solid templates`, code.includes("/*#__PURE__*/ template(") || code.includes("template("), true);
    }
  }
}

const scenarios = {
  async: async (tab, label) => {
    const snapshots = {};
    await tab.waitForSelector("#app p");
    snapshots.loading = await snapshotDom(tab);
    expect(`${label}: shows initial loading fallback`, snapshots.loading.html, "<div id=\"app\"><p>Loading…</p></div>");

    await tab.waitForSelector("#app select");
    snapshots.loaded = await snapshotDom(tab);
    expect(`${label}: initial selection`, await tab.textContent("#app p"), "Selection: Los Angeles, California");

    await tab.locator("#app select").nth(1).selectOption("San Francisco");
    await tab.waitForFunction(() => document.querySelector("#app p")?.textContent === "Selection: San Francisco, California");
    snapshots.cityPicked = await snapshotDom(tab);

    await tab.locator("#app select").nth(0).selectOption("Texas");
    // While getCities("Texas") is in flight, city select disables and selection keeps old committed text.
    await tab.waitForFunction(() => document.querySelectorAll("#app select")[1]?.disabled === true);
    const pendingText = await tab.textContent("#app p");
    expect(`${label}: keeps stale selection while cities load`, pendingText, "Selection: San Francisco, California");

    await tab.waitForFunction(() => document.querySelectorAll("#app select")[1]?.disabled === false);
    snapshots.stateChanged = await snapshotDom(tab);
    expect(`${label}: resets city when state changes`, await tab.textContent("#app p"), "Selection: Houston, Texas");
    return snapshots;
  },

  stores: async (tab, label) => {
    const snapshots = {};
    await tab.waitForSelector("#app ul li");
    snapshots.initial = await snapshotDom(tab);

    // Keep handle to first <li> to prove fine-grained update does not recreate the row.
    const stickersRow = await tab.locator("#app ul li").first().elementHandle();
    await tab.locator("#app ul li").first().getByRole("button", { name: "+" }).click();
    await tab.waitForFunction(() => document.querySelector("#app p")?.textContent === "Total: $34");
    expect(`${label}: bumping qty reuses <li> DOM node`, await tab.evaluate((el) => el.isConnected, stickersRow), true);
    snapshots.afterIncrement = await snapshotDom(tab);

    // Decrement T-shirt from 1 -> 0 removes it.
    await tab.locator("#app ul li").nth(1).getByRole("button", { name: "−" }).click();
    await tab.waitForFunction(() => document.querySelector("#app p")?.textContent === "Total: $9");
    snapshots.afterRemove = await snapshotDom(tab);

    // Add a mug.
    await tab.getByRole("button", { name: "Add a mug" }).click();
    await tab.waitForFunction(() => document.querySelector("#app p")?.textContent === "Total: $21");
    snapshots.afterAdd = await snapshotDom(tab);

    // Drain cart to empty fallback.
    for (let i = 0; i < 3; i += 1) {
      await tab.locator("#app ul li").first().getByRole("button", { name: "−" }).click();
    }
    await tab.locator("#app ul li").first().getByRole("button", { name: "−" }).click();
    await tab.waitForFunction(() => document.querySelector("#app ul li")?.textContent === "Your cart is empty.");
    snapshots.empty = await snapshotDom(tab);
    return snapshots;
  },

  projections: async (tab, label) => {
    const snapshots = {};
    await tab.waitForSelector("#app ul li");
    expect(`${label}: initial checked count`, await tab.textContent("#app p"), "Rows that re-ran on the last click: 1000");
    expect(`${label}: renders 1000 rows`, await tab.locator("#app ul li").count(), 1000);
    snapshots.initial = await snapshotDom(tab);

    await tab.locator("#app ul li").nth(17).click();
    await tab.waitForFunction(() => document.querySelector("#app p")?.textContent === "Rows that re-ran on the last click: 2");
    snapshots.select17 = await snapshotDom(tab);

    // Clicking the already-selected row re-runs 0 rows.
    await tab.locator("#app ul li").nth(17).click();
    await tab.waitForFunction(() => document.querySelector("#app p")?.textContent === "Rows that re-ran on the last click: 0");
    snapshots.reselect17 = await snapshotDom(tab);

    await tab.locator("#app ul li").nth(42).click();
    await tab.waitForFunction(() => document.querySelector("#app p")?.textContent === "Rows that re-ran on the last click: 2");
    snapshots.select42 = await snapshotDom(tab);
    return snapshots;
  },

  actions: async (tab, label) => {
    const snapshots = {};
    await tab.waitForSelector("#app p");
    snapshots.loading = await snapshotDom(tab);
    expect(`${label}: initial loading fallback`, snapshots.loading.html, "<div id=\"app\"><p>Loading todos…</p></div>");

    await tab.waitForSelector("#app form");
    snapshots.loaded = await snapshotDom(tab);

    // Tick "Fail the next save", then toggle todo #2 -> optimistic check + dim, then auto-revert + alert.
    await tab.locator("#app label", { hasText: "Fail the next save" }).locator("input").check();
    const secondTodo = tab.locator("#app label", { hasText: "Try optimistic actions" });
    await secondTodo.locator("input").click();

    await tab.waitForFunction(() => {
      const labelEl = [...document.querySelectorAll("#app label")].find((l) => l.textContent.includes("Try optimistic actions"));
      return labelEl?.style.opacity === "0.5" && labelEl.querySelector("input")?.checked === true;
    });
    snapshots.optimisticBeforeFail = await snapshotDom(tab);

    await tab.waitForFunction(() => document.querySelector("#app p[role=alert]")?.textContent === "The server rejected that change.");
    snapshots.revertedAfterFail = await snapshotDom(tab);
    expect(`${label}: failed toggle reverted automatically`, await secondTodo.locator("input").isChecked(), false);

    // Toggle todo #2 again (succeeds this time).
    await secondTodo.locator("input").click();
    await tab.waitForFunction(() => {
      const labelEl = [...document.querySelectorAll("#app label")].find((l) => l.textContent.includes("Try optimistic actions"));
      return labelEl?.style.opacity === "0.5" && labelEl.querySelector("input")?.checked === true;
    });
    snapshots.optimisticBeforeSave = await snapshotDom(tab);

    await tab.waitForFunction(() => {
      const labelEl = [...document.querySelectorAll("#app label")].find((l) => l.textContent.includes("Try optimistic actions"));
      return labelEl?.style.opacity === "1" && labelEl.querySelector("input")?.checked === true;
    });
    snapshots.afterToggleSave = await snapshotDom(tab);

    // Add a new todo -> optimistic pending row, then committed row.
    await tab.fill('#app input[name="text"]', "Ship parity tests");
    await tab.getByRole("button", { name: "Add" }).click();
    await tab.waitForFunction(() => {
      const labelEl = [...document.querySelectorAll("#app label")].find((l) => l.textContent.includes("Ship parity tests"));
      return labelEl?.style.opacity === "0.5";
    });
    snapshots.optimisticBeforeAdd = await snapshotDom(tab);

    await tab.waitForFunction(() => {
      const labelEl = [...document.querySelectorAll("#app label")].find((l) => l.textContent.includes("Ship parity tests"));
      return labelEl?.style.opacity === "1";
    });
    snapshots.afterAddSave = await snapshotDom(tab);
    return snapshots;
  },

  sierpinski: async (tab, label) => {
    const snapshots = {};
    await tab.waitForFunction(() => document.getElementById("app")?.textContent === "Loading...");
    snapshots.loading = await snapshotDom(tab);
    expect(`${label}: shows initial loading fallback`, snapshots.loading.html, "<div id=\"app\">Loading...</div>");

    await tab.waitForSelector("#app .container .dot", { timeout: 15000 });
    const dotCount = await tab.locator("#app .container .dot").count();
    expect(`${label}: renders 729 dots`, dotCount, 729);

    // Geometry and initial background snapshot (masking live transform and tick digit).
    const geometry = await tab.evaluate(() =>
      [...document.querySelectorAll("#app .dot")].map((d) => ({
        w: d.style.width,
        h: d.style.height,
        l: d.style.left,
        t: d.style.top,
        r: d.style.borderRadius,
        lh: d.style.lineHeight,
        bg: d.style.background,
      }))
    );
    snapshots.geometry = geometry;

    // Verify rAF animates container transform.
    const t1 = await tab.evaluate(() => document.querySelector("#app .container")?.style.transform);
    await tab.waitForFunction(
      (prev) => document.querySelector("#app .container")?.style.transform !== prev,
      t1
    );

    // Hover dot #0 -> yellow background & **N** text, then unhover -> blue & N.
    const firstDot = tab.locator("#app .dot").first();
    await firstDot.dispatchEvent("mouseenter");
    await tab.waitForFunction(() => document.querySelector("#app .dot")?.textContent?.startsWith("**"));
    const hovered = await tab.evaluate(() => {
      const d = document.querySelector("#app .dot");
      return { bg: getComputedStyle(d).backgroundColor, starred: /^\*\*\d+\*\*$/.test(d.textContent) };
    });
    expect(`${label}: hover highlights dot`, hovered, { bg: "rgb(255, 255, 0)", starred: true });

    await firstDot.dispatchEvent("mouseleave");
    await tab.waitForFunction(() => !document.querySelector("#app .dot")?.textContent?.startsWith("**"));
    const unhovered = await tab.evaluate(() => {
      const d = document.querySelector("#app .dot");
      return { bg: getComputedStyle(d).backgroundColor, plain: /^\d+$/.test(d.textContent) };
    });
    expect(`${label}: mouseleave restores dot`, unhovered, { bg: "rgb(97, 218, 251)", plain: true });

    // Wait for seconds to tick and verify all 729 dots update atomically to the same value.
    const initialDigit = await tab.evaluate(() => document.querySelector("#app .dot")?.textContent);
    await tab.waitForFunction(
      (prev) => document.querySelector("#app .dot")?.textContent !== prev,
      initialDigit,
      { timeout: 15000 }
    );
    const uniqueDigits = await tab.evaluate(() => new Set([...document.querySelectorAll("#app .dot")].map((d) => d.textContent)).size);
    expect(`${label}: all 729 dots flip atomically on tick`, uniqueDigits, 1);

    return snapshots;
  },

  todomvc: async (tab, label) => {
    const snapshots = {};
    const setRand = (n) => tab.evaluate((v) => { window.__rand = v; }, n);
    const waitSettled = () => tab.waitForFunction(() => document.querySelectorAll("#app .todo.pending").length === 0);

    await tab.waitForSelector("#app .loading");
    snapshots.loading = await snapshotDom(tab);
    expect(`${label}: initial loading fallback`, snapshots.loading.html.includes("Loading…"), true);

    await tab.waitForFunction(() => !document.querySelector("#app .loading"));
    snapshots.empty = await snapshotDom(tab);

    // 1. Add todo #1 (succeeds).
    await setRand(0.9);
    await tab.fill("#app .new-todo", "Read Solid 2 docs");
    await tab.press("#app .new-todo", "Enter");
    await tab.waitForSelector("#app .todo.pending");
    snapshots.add1Pending = await snapshotDom(tab);
    await waitSettled();
    snapshots.add1Saved = await snapshotDom(tab);

    // 2. Add todo #2 (fails -> stays visible with .errored + .retry).
    await setRand(0.1);
    await tab.fill("#app .new-todo", "Ship optimistic TodoMVC");
    await tab.press("#app .new-todo", "Enter");
    await tab.waitForSelector("#app .todo.pending");
    await tab.waitForSelector("#app .todo.errored .retry");
    snapshots.add2Failed = await snapshotDom(tab);

    // 3. Retry todo #2 (succeeds).
    await setRand(0.9);
    await tab.click("#app .todo.errored .retry");
    await tab.waitForSelector("#app .todo.pending");
    await tab.waitForFunction(() => document.querySelectorAll("#app .todo.errored, #app .todo.pending").length === 0);
    snapshots.add2Retried = await snapshotDom(tab);

    // 4. Toggle todo #1 (succeeds) and check hash filters.
    await tab.locator("#app .todo").first().locator(".toggle").click();
    await tab.waitForSelector("#app .todo.pending");
    await waitSettled();
    snapshots.afterToggle1 = await snapshotDom(tab);

    await tab.click("#app .filters a[href='#/active']");
    await tab.waitForFunction(() => document.querySelectorAll("#app .todo").length === 1);
    snapshots.filterActive = await snapshotDom(tab);

    await tab.click("#app .filters a[href='#/completed']");
    await tab.waitForFunction(() => document.querySelector("#app .todo label")?.textContent === "Read Solid 2 docs");
    snapshots.filterCompleted = await snapshotDom(tab);

    await tab.click("#app .filters a[href='#/']");
    await tab.waitForFunction(() => document.querySelectorAll("#app .todo").length === 2);

    // 5. Failed toggle on todo #2 reverts checked state + shows retry, then retry succeeds.
    await setRand(0.1);
    await tab.locator("#app .todo").nth(1).locator(".toggle").click();
    await tab.waitForSelector("#app .todo.errored .retry");
    snapshots.toggle2Failed = await snapshotDom(tab);

    await setRand(0.9);
    await tab.click("#app .todo.errored .retry");
    await tab.waitForFunction(() => document.querySelectorAll("#app .todo.errored, #app .todo.pending").length === 0);
    snapshots.toggle2Retried = await snapshotDom(tab);

    // 6. Bulk clearCompleted fails -> fans out per-item retry, then clearCompleted succeeds.
    await setRand(0.1);
    await tab.click("#app .clear-completed");
    await tab.waitForFunction(() => document.querySelectorAll("#app .todo.errored .retry").length === 2);
    snapshots.clearFailed = await snapshotDom(tab);

    await setRand(0.9);
    await tab.click("#app .clear-completed");
    await tab.waitForFunction(() => document.querySelectorAll("#app .todo").length === 0);
    snapshots.cleared = await snapshotDom(tab);
    return snapshots;
  },
};

const routes = {};
for (const example of examples) {
  for (const variant of variants) {
    routes[`/${example}/${variant}`] = htmlPage(`/${example}/${variant}.js`);
    routes[`/${example}/${variant}.js`] = bundles[example][variant];
  }
}

const { server, origin } = await serve(routes);
const browser = await launch();

try {
  for (const example of examples) {
    const results = {};
    for (const variant of variants) {
      const tab = await browser.newPage();
      if (example === "todomvc") {
        await tab.addInitScript(() => {
          localStorage.clear();
          window.__rand = 0.9;
          Math.random = () => window.__rand;
        });
      }
      const problems = watchProblems(tab);
      await tab.goto(`${origin}/${example}/${variant}`);
      const snapshots = await scenarios[example](tab, `${example} (${variant})`);
      expect(`${example} (${variant}): no page errors or warnings`, problems, []);
      results[variant] = snapshots;
      await tab.close();
    }

    const steps = Object.keys(results["solid-tsx"]);
    for (const variant of ["purs-runtime", "purs-compiled"]) {
      for (const step of steps) {
        expect(
          `${example}: ${variant} matches solid-tsx at "${step}"`,
          diff(results[variant][step], results["solid-tsx"][step]),
          null
        );
      }
    }
  }
} finally {
  await browser.close();
  server.close();
}

report();
