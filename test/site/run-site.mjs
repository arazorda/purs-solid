// Tests the built documentation site (`site/dist`) in headless Chromium:
// SSR hydration with every element claimed, instant client-side routing via
// Solid.Router, reactive document title updates via Solid.Meta, hash scrolling,
// interactive counter and TOC, and external API links bypassing the router.
import { existsSync, readFileSync } from "node:fs";
import { join } from "node:path";
import { checks, launch, rootDir, serve, watchProblems } from "../support.mjs";

const { expect, report } = checks("site");
const distDir = join(rootDir, "site", "dist");
if (!existsSync(join(distDir, "index.html"))) {
  throw new Error("site/dist is missing; run `npm run build:site -- --no-api` first");
}

const landingHtml = readFileSync(join(distDir, "index.html"), "utf8");
const docsHtml = readFileSync(join(distDir, "docs", "index.html"), "utf8");
const markSsr = (html) =>
  html.replace(
    '<script type="module" src="/client.js"></script>',
    '<script>for (const el of document.querySelectorAll("#app *")) el.__ssr = true;</script><script type="module" src="/client.js"></script>'
  );

const { server, origin } = await serve({
  "/": markSsr(landingHtml),
  "/docs": markSsr(docsHtml),
  "/docs/": markSsr(docsHtml),
  "/client.js": join(distDir, "client.js"),
  "/style.css": join(distDir, "style.css"),
  "/api/": "<!doctype html><html><head><title>API Docs</title></head><body><h1>API Reference</h1></body></html>",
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

  // 5. External `/api/` link bypasses router and loads static API docs
  await tab.click('header.top nav a[href="/api/"]');
  await tab.waitForFunction(() => document.title === "API Docs");
  expect("API link loaded static page outside router", await tab.textContent("h1"), "API Reference");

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
} finally {
  await browser.close();
  server.close();
}

report();
