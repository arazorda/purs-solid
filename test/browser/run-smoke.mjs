// The examples, as minified bundles in a real browser, with and without
// compiled views.
import { join } from "node:path";
import { bundle, checks, launch, open, page, rootDir, serve } from "../support.mjs";

const { catches, report } = checks("browser-smoke");

const withApp = async (browser, module, compiled, run) => {
  const outfile = join(rootDir, "dist", "browser-smoke", compiled ? "compiled" : "runtime", `${module}.js`);
  const modules = await bundle(module, outfile, { compiled });
  const props = Object.keys(modules).find((id) => id.endsWith("Solid.Internal.Props/foreign.js"));
  catches(`${module} has an element that isn't compiled, so it's slow and ships the code to create it`, modules[props].code.includes("dynamic("), !compiled);
  const { server, origin } = await serve({ "/": page("/app.js"), "/app.js": outfile });
  const { tab, problems } = await open(browser);
  try {
    await run(tab, origin);
    catches(`${module} logs an error or warning`, problems, []);
  } finally {
    server.close();
  }
};

const counter = async (tab, origin) => {
  await tab.goto(origin);
  await tab.click("text=+ step");
  await tab.click(".counter-presets >> text=5");
  await tab.click("text=+ step");
  catches("a delegated click is lost, or a handler reads a stale signal", await tab.textContent(".counter-value"), "6");
  catches("a derived value or class doesn't follow its signal", await tab.locator(".counter-meta span").evaluateAll((spans) => spans.map((el) => [el.textContent, el.className])), [["12", ""], ["positive", "positive"]]);
  catches("a list misses an appended row", await tab.locator(".counter-log li").count(), 4);
  await tab.click(".counter-log-head >> text=Clear");
  catches("an emptied list doesn't switch to its fallback", await tab.textContent(".counter-empty"), "No events yet.");
};

const todomvc = async (tab, origin) => {
  // Every third save fails at random. The tests decide which.
  await tab.addInitScript(() => {
    window.failSaves = false;
    Math.random = () => (window.failSaves ? 0 : 1);
  });
  const failSaves = (fail) => tab.evaluate((value) => { window.failSaves = value; }, fail);
  const settled = () => tab.waitForFunction(() => document.querySelectorAll(".todo.pending").length === 0);
  const titles = () => tab.locator(".todo label").allTextContents();
  const add = async (title) => {
    await tab.fill(".new-todo", title);
    await tab.press(".new-todo", "Enter");
    await tab.waitForSelector(".todo.pending");
  };

  await tab.goto(origin);
  await add("write bindings");
  catches("the draft isn't cleared at once", await tab.inputValue(".new-todo"), "");
  await add("ship solid 2");
  await settled();
  catches("two overlapping saves lose one of the todos", await titles(), ["write bindings", "ship solid 2"]);

  const first = tab.locator(".todo").first();
  const row = await first.elementHandle();
  await first.locator(".toggle").click();
  await tab.waitForSelector(".todo.pending");
  await settled();
  catches("a saved change is lost when its action ends", await first.getAttribute("class"), "todo completed");
  catches("a reload recreates the rows", await row.evaluate((el) => el.isConnected), true);

  await tab.click("text=Active");
  await tab.waitForFunction(() => document.querySelectorAll(".todo").length === 1);
  catches("a filtered list shows the wrong rows", await titles(), ["ship solid 2"]);
  await tab.click(".filters >> text=All");

  await failSaves(true);
  await tab.locator(".toggle").nth(1).click();
  await tab.waitForSelector(".retry");
  catches("a failed save keeps its optimistic write", await tab.locator(".toggle").nth(1).isChecked(), false);
  await failSaves(false);
  await tab.click(".retry");
  await tab.waitForFunction(() => document.querySelectorAll(".todo.errored, .todo.pending").length === 0);
  catches("a retried save doesn't stick", await tab.locator(".toggle").nth(1).isChecked(), true);

  await tab.click(".clear-completed");
  await tab.waitForFunction(() => document.querySelectorAll(".main, .footer").length === 0);
  await tab.waitForFunction(() => localStorage.TODOS === "[]");
};

// The elements of `Test.Elements` at first and after each change.
const elements = async (compiled) => {
  const states = [];
  await withApp(browser, "Test.Elements", compiled, async (tab, origin) => {
    const state = () => tab.$$eval("#all *", (all) => all.map((el) => {
      const values = { class: [...el.classList].sort().join(" "), style: el.style.cssText };
      const attributes = [...el.attributes].filter(({ name }) => name !== "xmlns").map(({ name, value }) => `${name}=${values[name] ?? value}`);
      return [el.namespaceURI, el.localName, attributes.sort(), el.textContent, el.value, el.checked].join("|");
    }));
    await tab.goto(origin);
    states.push(await state());
    await tab.click("#add");
    states.push(await state());
    await tab.fill("#text", "x");
    states.push(await state());
  });
  return states;
};

const browser = await launch();
try {
  await Promise.all([true, false].flatMap((compiled) => [
    withApp(browser, "Examples.Counter", compiled, counter),
    withApp(browser, "Examples.TodoMVC", compiled, todomvc),
  ]));
  const [compiled, created] = await Promise.all([elements(true), elements(false)]);
  catches("a prop or child is compiled to something else than it is without the plugin", compiled, created);
} finally {
  await browser.close();
}
report();
