import { join } from "node:path";
import { bundle, checks, launch, page, rootDir, serve, watchProblems } from "../support.mjs";

const { expect, report } = checks("browser-smoke");

const withApp = async (browser, module, run) => {
  const outfile = join(rootDir, "dist", "browser-smoke", `${module}.js`);
  bundle(module, outfile);
  const { server, origin } = await serve({ "/": page("/app.js"), "/app.js": outfile });
  const tab = await browser.newPage();
  const problems = watchProblems(tab);
  try {
    await tab.goto(origin);
    await run(tab);
    expect(`${module}: no page errors or warnings`, problems, []);
  } finally {
    await tab.close();
    server.close();
  }
};

const counter = async (tab) => {
  const value = () => tab.textContent(".counter-value");
  await tab.waitForSelector(".counter-value");
  expect("counter starts at 0", await value(), "0");
  await tab.click("text=+ step");
  await tab.click("text=+ step");
  expect("+ step twice", await value(), "2");
  await tab.click(".counter-presets >> text=5");
  await tab.click("text=+ step");
  expect("step preset 5", await value(), "7");
  expect("doubled follows", await tab.textContent(".counter-meta span"), "14");
  expect("trend class is reactive", await tab.getAttribute(".counter-meta span:nth-of-type(2)", "class"), "positive");
  await tab.click("text=Reset");
  expect("reset", await value(), "0");
  expect("event log entries", await tab.locator(".counter-log li").count(), 6);
  await tab.click(".counter-log-head >> text=Clear");
  expect("log cleared", await tab.textContent(".counter-empty"), "No events yet.");
};

const todomvc = async (tab) => {
  await tab.evaluate(() => {
    window.__rand = 0.9;
    Math.random = () => window.__rand;
  });
  const add = async (title) => {
    await tab.fill(".new-todo", title);
    await tab.press(".new-todo", "Enter");
  };
  const waitSettled = () => tab.waitForFunction(() => document.querySelectorAll(".todo.pending").length === 0);
  const titles = () => tab.$$eval(".todo-list .todo label", (nodes) => nodes.map((n) => n.textContent));

  await tab.waitForSelector(".new-todo");
  await tab.waitForFunction(() => !document.querySelector(".loading"));

  await add("write bindings");
  await tab.waitForSelector(".todo.pending");
  expect("draft cleared immediately", await tab.inputValue(".new-todo"), "");
  await waitSettled();

  await add("ship solid 2");
  await tab.waitForSelector(".todo.pending");
  await waitSettled();
  expect("todos added", await titles(), ["write bindings", "ship solid 2"]);
  expect("count", await tab.textContent(".todo-count"), "2 items left");

  const firstRow = tab.locator(".todo").first();
  const firstRowHandle = await firstRow.elementHandle();
  await firstRow.locator(".toggle").check();
  await tab.waitForSelector(".todo.pending");
  await waitSettled();
  expect("toggle marks completed", await firstRow.getAttribute("class"), "todo completed");
  expect("count after toggle", await tab.textContent(".todo-count"), "1 item left");
  expect("row DOM reused after refresh", await tab.evaluate((el) => el.isConnected, firstRowHandle), true);

  await tab.click(".filters a[href='#/active']");
  await tab.waitForFunction(() => document.querySelectorAll(".todo").length === 1);
  expect("active filter", await titles(), ["ship solid 2"]);
  expect("selected filter class", await tab.getAttribute(".filters a[href='#/active']", "class"), "selected");
  await tab.click(".filters a[href='#/completed']");
  await tab.waitForFunction(() => document.querySelector(".todo label")?.textContent === "write bindings");
  expect("completed filter", await titles(), ["write bindings"]);
  await tab.click(".filters a[href='#/']");
  await tab.waitForFunction(() => document.querySelectorAll(".todo").length === 2);

  // Exercise failure + per-item retry.
  await tab.evaluate(() => { window.__rand = 0.1; });
  await tab.locator(".todo").nth(1).locator(".toggle").check();
  await tab.waitForSelector(".todo.errored .retry");
  expect("failed toggle reverts checked state", await tab.locator(".todo").nth(1).locator(".toggle").isChecked(), false);
  await tab.evaluate(() => { window.__rand = 0.9; });
  await tab.locator(".todo.errored .retry").click();
  await tab.waitForFunction(() => document.querySelectorAll(".todo.errored, .todo.pending").length === 0);
  expect("retry completes toggle", await tab.locator(".todo").nth(1).locator(".toggle").isChecked(), true);

  await tab.click(".clear-completed");
  await tab.waitForFunction(() => document.querySelectorAll(".todo").length === 0);
  expect("clear completed hides main and footer", await tab.locator(".main, .footer").count(), 0);
};

const browser = await launch();
try {
  await withApp(browser, "Examples.Counter", counter);
  await withApp(browser, "Examples.TodoMVC", todomvc);
} finally {
  await browser.close();
}
report();
