// Tests the built documentation site (`site/dist`) in headless Chromium:
// SSR hydration with every element claimed, instant client-side routing via
// Solid.Router, reactive document title updates via Solid.Meta, hash scrolling,
// interactive counter and TOC, and external API links bypassing the router.
import { existsSync, readFileSync } from "node:fs";
import { join } from "node:path";
import { checks, launch, rootDir, serve, watchProblems } from "../support.mjs";

const { expect, report } = checks("site");
const pursuit = "https://pursuit.purescript.org/packages/purescript-purs-solid";
const distDir = join(rootDir, "site", "dist");
if (!existsSync(join(distDir, "index.html"))) {
  throw new Error("site/dist is missing; run `npm run build:site` first");
}

const landingHtml = readFileSync(join(distDir, "index.html"), "utf8");
const docsHtml = readFileSync(join(distDir, "docs", "index.html"), "utf8");
const examplesHtml = readFileSync(join(distDir, "examples", "index.html"), "utf8");
const todoHtml = readFileSync(join(distDir, "examples", "todo", "index.html"), "utf8");
const asyncHtml = readFileSync(join(distDir, "examples", "async", "index.html"), "utf8");
const storesHtml = readFileSync(join(distDir, "examples", "stores", "index.html"), "utf8");
const projectionsHtml = readFileSync(join(distDir, "examples", "projections", "index.html"), "utf8");
const actionsHtml = readFileSync(join(distDir, "examples", "actions", "index.html"), "utf8");
const sierpinskiHtml = readFileSync(join(distDir, "examples", "sierpinski", "index.html"), "utf8");
const markSsr = (html) =>
  html.replace(
    '<script type="module" src="/client.js"></script>',
    '<script>for (const el of document.querySelectorAll("#app *")) el.__ssr = true;</script><script type="module" src="/client.js"></script>'
  );

const { server, origin } = await serve({
  "/": markSsr(landingHtml),
  "/docs": markSsr(docsHtml),
  "/docs/": markSsr(docsHtml),
  "/examples": markSsr(examplesHtml),
  "/examples/": markSsr(examplesHtml),
  "/examples/todo": markSsr(todoHtml),
  "/examples/todo/": markSsr(todoHtml),
  "/examples/async": markSsr(asyncHtml),
  "/examples/async/": markSsr(asyncHtml),
  "/examples/stores": markSsr(storesHtml),
  "/examples/stores/": markSsr(storesHtml),
  "/examples/projections": markSsr(projectionsHtml),
  "/examples/projections/": markSsr(projectionsHtml),
  "/examples/actions": markSsr(actionsHtml),
  "/examples/actions/": markSsr(actionsHtml),
  "/examples/sierpinski": markSsr(sierpinskiHtml),
  "/examples/sierpinski/": markSsr(sierpinskiHtml),
  "/client.js": join(distDir, "client.js"),
  "/style.css": join(distDir, "style.css"),
});

const browser = await launch();
try {
  // 1. Direct load of `/` + hydration + counter + instant SPA navigation to `/docs`
  const tab = await browser.newPage();
  const problems = watchProblems(tab);
  await tab.goto(origin);
  await tab.waitForSelector("#demo button");
  // Wait for module script hydration
  await tab.waitForFunction(() => document.querySelector("#app *") !== null);
  await tab.click("#demo button");
  await tab.waitForFunction(() => document.querySelector("#demo span")?.textContent === "1");

  const landingReused = await tab.evaluate(() => {
    const all = Array.from(document.querySelectorAll("#app *"));
    return { total: all.length, fromServer: all.filter((el) => el.__ssr === true).length };
  });
  expect("landing hydration claims every SSR element", landingReused.fromServer, landingReused.total);
  expect("landing title", await tab.title(), "purs-solid: Solid 2 for PureScript");
  expect("counter increments after hydration", await tab.textContent("#demo span"), "1");
  expect("counter doubled memo updates", await tab.textContent("#demo small"), "doubled: 2");

  // Plant a window marker to prove subsequent navigations are instant SPA transitions (no reload)
  await tab.evaluate(() => {
    window.__spa = "alive";
  });

  // 2. Click `Docs` in top nav -> instant SPA transition to `/docs`
  await tab.click('header.top nav a[href="/docs"]');
  await tab.waitForSelector("#toc");
  expect("SPA marker survived / -> /docs navigation", await tab.evaluate(() => window.__spa), "alive");
  expect("pathname updated to /docs", await tab.evaluate(() => location.pathname), "/docs");
  expect("Solid.Meta updated title on /docs", await tab.title(), "Docs · purs-solid");
  expect("Docs nav link marked aria-current=page", await tab.getAttribute('header.top nav a[href="/docs"]', "aria-current"), "page");
  expect("Type safety section rendered", await tab.textContent("#type-safety h2"), "Type safety and enforcement");
  expect("Solid differences section rendered", await tab.textContent("#solid-differences h2"), "Solid 2 + TS vs. purs-solid");
  expect("All 13 comparison cards rendered", await tab.evaluate(() => document.querySelectorAll("#solid-differences .compare").length), 13);

  const modules = await tab.locator(".api a").evaluateAll(links =>
    links.map(link => ({ name: link.textContent, href: link.href }))
  );
  expect("guide links include Solid.Signal", modules.some(link => link.name === "Solid.Signal"), true);
  expect("every module links to its Pursuit docs", modules.every(link => link.href === `${pursuit}/docs/${link.name}`), true);

  // 3. Click brand link -> instant SPA transition back to `/`
  await tab.click("header.top a.brand");
  await tab.waitForSelector("#demo button");
  expect("SPA marker survived /docs -> / navigation", await tab.evaluate(() => window.__spa), "alive");
  expect("pathname updated back to /", await tab.evaluate(() => location.pathname), "/");
  expect("Solid.Meta restored landing title", await tab.title(), "purs-solid: Solid 2 for PureScript");
  await tab.click("#demo button");
  expect("counter works after returning to /", await tab.textContent("#demo span"), "1");

  // 4. Click `Type safety model` hash CTA -> SPA transition to `/docs#type-safety` and scroll into view
  await tab.click('a[href="/docs#type-safety"]');
  await tab.waitForSelector("#type-safety");
  expect("SPA marker survived / -> /docs#type-safety navigation", await tab.evaluate(() => window.__spa), "alive");
  expect("location moved to /docs#type-safety", await tab.evaluate(() => location.pathname + location.hash), "/docs#type-safety");
  const typeSafetyTop = await tab.evaluate(() => Math.round(document.getElementById("type-safety").getBoundingClientRect().top));
  expect("hash navigation scrolled #type-safety near top", typeSafetyTop >= 0 && typeSafetyTop <= 160, true);

  // 4b. Click TOC link `#solid-differences` -> scrolls to `#solid-differences` and updates active TOC item
  await tab.click('#toc a[href="#solid-differences"]');
  await tab.waitForFunction(() => document.querySelector("#toc li a.active")?.textContent === "Solid 2 + TS vs. purs-solid");
  expect("SPA marker survived in-page TOC jump", await tab.evaluate(() => window.__spa), "alive");
  expect("TOC click scrolled and activated #solid-differences", await tab.textContent("#toc li a.active"), "Solid 2 + TS vs. purs-solid");

  // 4c. Click `Examples` in top nav -> instant SPA transition to `/examples` and live examples tour
  await tab.click('header.top nav a[href="/examples"]');
  await tab.waitForSelector(".examples-grid");
  expect("SPA marker survived /docs -> /examples navigation", await tab.evaluate(() => window.__spa), "alive");
  expect("pathname updated to /examples", await tab.evaluate(() => location.pathname), "/examples");
  expect("Solid.Meta updated title on /examples", await tab.title(), "Examples · purs-solid");
  expect("All 6 example cards rendered", await tab.locator(".example-card").count(), 6);

  // Switch into live Draft Stores example
  await tab.click('.example-card a[href="/examples/stores"]');
  await tab.waitForSelector("#example-live ul li");
  expect("SPA marker survived /examples -> /examples/stores", await tab.evaluate(() => window.__spa), "alive");
  await tab.locator("#example-live ul li").first().getByRole("button", { name: "+" }).click();
  await tab.waitForFunction(() => document.querySelector("#example-live p")?.textContent === "Total: $34");
  expect("live Stores example works inside site", await tab.textContent("#example-live p"), "Total: $34");

  // Switch via pill bar to Projections example
  await tab.click('.example-switcher a[href="/examples/projections"]');
  await tab.waitForSelector("#example-live ul li");
  await tab.locator("#example-live ul li").nth(17).click();
  await tab.waitForFunction(() => document.querySelector("#example-live p")?.textContent === "Rows that re-ran on the last click: 2");
  expect("live Projections example works inside site", await tab.textContent("#example-live p"), "Rows that re-ran on the last click: 2");

  // 5. Keep tests offline while verifying real external navigation to Pursuit.
  expect("API docs are hosted externally", existsSync(join(distDir, "api")), false);
  expect("footer links to Pursuit", await tab.getAttribute('footer.bottom a[rel="external"]', "href"), pursuit);
  await tab.route(pursuit, route => route.fulfill({ contentType: "text/html", body: "<h1>Pursuit</h1>" }));
  await tab.click('header.top nav a[rel="external"]');
  await tab.waitForURL(pursuit);
  expect("API link bypasses the site router", await tab.evaluate(() => window.__spa), undefined);

  expect("no page errors or warnings during landing + SPA tour", problems, []);
  await tab.close();

  // 6. Direct load of `/docs` hydrates every SSR element cleanly
  const docsTab = await browser.newPage();
  const docsProblems = watchProblems(docsTab);
  await docsTab.goto(`${origin}/docs`);
  await docsTab.waitForSelector("#toc li a.active");
  const docsReused = await docsTab.evaluate(() => {
    const all = Array.from(document.querySelectorAll("#app *"));
    return { total: all.length, fromServer: all.filter((el) => el.__ssr === true).length };
  });
  expect("docs hydration claims every SSR element", docsReused.fromServer, docsReused.total);
  expect("direct /docs title", await docsTab.title(), "Docs · purs-solid");
  expect("TOC highlights initial section", await docsTab.textContent("#toc li a.active"), "Install");

  // Scroll down to Solid differences and confirm TOC updates reactively
  await docsTab.evaluate(() => document.getElementById("solid-differences").scrollIntoView());
  await docsTab.waitForFunction(() => document.querySelector("#toc li a.active")?.textContent === "Solid 2 + TS vs. purs-solid");
  expect("TOC tracks scroll reactively", await docsTab.textContent("#toc li a.active"), "Solid 2 + TS vs. purs-solid");
  expect("no page errors or warnings on direct /docs load", docsProblems, []);
  await docsTab.close();

  // 7. Direct load of `/examples` hydrates cleanly
  const exTab = await browser.newPage();
  const exProblems = watchProblems(exTab);
  await exTab.goto(`${origin}/examples`);
  await exTab.waitForSelector(".examples-grid");
  const exReused = await exTab.evaluate(() => {
    const all = Array.from(document.querySelectorAll("#app *"));
    return { total: all.length, fromServer: all.filter((el) => el.__ssr === true).length };
  });
  expect("examples index hydration claims every SSR element", exReused.fromServer, exReused.total);
  expect("direct /examples title", await exTab.title(), "Examples · purs-solid");
  expect("no page errors or warnings on direct /examples load", exProblems, []);
  await exTab.close();

  // 8. Direct load of `/examples/todo` hydrates cleanly and runs live TodoMVC
  const todoTab = await browser.newPage();
  await todoTab.addInitScript(() => {
    localStorage.clear();
    Math.random = () => 0.9;
  });
  const todoProblems = watchProblems(todoTab);
  await todoTab.goto(`${origin}/examples/todo`);
  await todoTab.waitForSelector("#example-live .new-todo");
  await todoTab.waitForFunction(() => !document.querySelector("#example-live .loading"));
  await todoTab.fill("#example-live .new-todo", "Deploy examples page");
  await todoTab.press("#example-live .new-todo", "Enter");
  await todoTab.waitForSelector("#example-live .todo.pending");
  await todoTab.waitForFunction(() => document.querySelectorAll("#example-live .todo.pending").length === 0);
  expect("direct /examples/todo title", await todoTab.title(), "TodoMVC (Three-Layer Async & Optimistic) · Examples · purs-solid");
  expect("live TodoMVC on /examples/todo saves task", await todoTab.textContent("#example-live .todo label"), "Deploy examples page");
  await todoTab.click("#example-live .filters a[href='#/active']");
  await todoTab.waitForFunction(() => location.hash === "#/active");
  expect("hash filter stays on /examples/todo", await todoTab.evaluate(() => location.pathname + location.hash), "/examples/todo#/active");
  expect("no page errors or warnings on direct /examples/todo load", todoProblems, []);
  await todoTab.close();

  // Verify real styles, including dynamic content after each demo has mounted.
  const layouts = await browser.newPage({ reducedMotion: "reduce" });
  const routes = {
    "/": "#demo button",
    "/docs": "#toc a.active",
    "/examples": ".example-card",
    "/examples/todo": ".new-todo",
    "/examples/actions": "#example-live form",
    "/examples/async": "#example-live select",
    "/examples/stores": "#example-live li",
    "/examples/projections": "#example-live li",
    "/examples/sierpinski": "#example-live .dot",
  };
  for (const [route, ready] of Object.entries(routes)) {
    await layouts.goto(origin + route);
    await layouts.waitForSelector(ready);
    expect(`${route} stylesheet applied`, await layouts.locator("header.top").evaluate(el => getComputedStyle(el).position), "sticky");
    for (const width of [1440, 1024, 768, 390, 320]) {
      await layouts.setViewportSize({ width, height: 800 });
      const fits = await layouts.evaluate(() => {
        const header = document.querySelector("header.top");
        const nav = header.querySelector("nav").getBoundingClientRect();
        return document.documentElement.scrollWidth <= innerWidth &&
          header.querySelector(".brand").getBoundingClientRect().right <= nav.left &&
          nav.right <= innerWidth;
      });
      expect(`${route} fits at ${width}px`, fits, true);
    }

    // Exercise the narrow layout with real controls and changing state.
    const live = layouts.locator("#example-live");
    if (route === "/examples/async") {
      await live.locator("select").first().selectOption("Texas");
      await layouts.waitForSelector("#example-live select:disabled");
      await live.getByText("Selection: Houston, Texas").waitFor();
    } else if (route === "/examples/actions") {
      await live.getByLabel("Fail the next save").check();
      const todo = live.getByLabel("Try optimistic actions");
      await todo.click();
      await live.getByText("The server rejected that change.").waitFor();
      expect("failed toggle rolls back on mobile", await todo.isChecked(), false);
    } else if (route === "/examples/stores") {
      for (let i = 0; i < 3; i++) await live.getByRole("button", { name: "−" }).first().click();
      await live.getByText("Your cart is empty.").waitFor();
      await live.getByRole("button", { name: "Add a mug" }).click();
      expect("empty cart recovers on mobile", await live.locator("p").textContent(), "Total: $12");
    } else if (route === "/examples/sierpinski") {
      const visible = await live.evaluate(stage => {
        const bounds = stage.getBoundingClientRect();
        return [...stage.querySelectorAll(".dot")].filter(dot => {
          const rect = dot.getBoundingClientRect();
          return rect.left >= bounds.left && rect.right <= bounds.right &&
            rect.top >= bounds.top && rect.bottom <= bounds.bottom;
        }).length;
      });
      expect("all triangle dots fit on mobile", visible, 729);
    }
  }
  await layouts.close();
} finally {
  await browser.close();
  server.close();
}

report();
