// The built site, in a real browser.
import { existsSync, globSync, readFileSync } from "node:fs";
import { join } from "node:path";
import { checks, launch, open, rootDir, serve } from "../support.mjs";

const { catches, report } = checks("site");
const dist = join(rootDir, "site", "dist");
const files = globSync("**/*.*", { cwd: dist }).map((file) =>
  file.endsWith("index.html") ? [`/${file.slice(0, -"/index.html".length)}`, readFileSync(join(dist, file), "utf8")] : [`/${file}`, join(dist, file)]
);
const { server, origin } = await serve(Object.fromEntries(files));
const browser = await launch();

// One page each, and what shows that its example runs.
const pages = {
  "/": ".counter",
  "/docs": "#toc",
  "/examples": ".grid",
  "/examples/todo": ".new-todo",
  "/examples/async": "#example select",
  "/examples/stores": "#example li",
  "/examples/projections": "#example li",
  "/examples/actions": "#example form",
  "/examples/sierpinski": "#example .dot",
};

const checkPage = async ([path, ready]) => {
  const { tab, problems } = await open(browser);
  // "interactive" comes after parsing and before the page's scripts.
  await tab.addInitScript(() => {
    document.addEventListener("readystatechange", () => {
      if (document.readyState === "interactive") window.serverElements = [...document.querySelectorAll("#app *")];
    });
  });
  await tab.goto(origin + path);
  await tab.waitForSelector(ready);
  catches(`${path} was prerendered empty`, await tab.evaluate(() => window.serverElements.length > 10), true);
  catches(`${path} recreates its header while hydrating`, await tab.evaluate(() => window.serverElements.includes(document.querySelector("header.top nav a"))), true);
  const overflowing = [];
  for (const width of [1280, 768, 320]) {
    await tab.setViewportSize({ width, height: 800 });
    if (await tab.evaluate(() => document.documentElement.scrollWidth > innerWidth)) overflowing.push(width);
  }
  catches(`${path} scrolls sideways`, overflowing, []);
  const meta = await tab.evaluate(() => ({
    canonical: document.querySelector('link[rel="canonical"]')?.getAttribute("href"),
    ogTitle: document.querySelector('meta[property="og:title"]')?.getAttribute("content"),
    ogImage: document.querySelector('meta[property="og:image"]')?.getAttribute("content"),
    twitterCard: document.querySelector('meta[name="twitter:card"]')?.getAttribute("content"),
    twitterImage: document.querySelector('meta[name="twitter:image"]')?.getAttribute("content"),
  }));
  const expectedImage = `https://purs-solid.vercel.app/og/${path === "/" ? "home" : path.slice(1).replaceAll("/", "-")}.png`;
  catches(`${path} has wrong canonical URL`, meta.canonical, `https://purs-solid.vercel.app${path}`);
  catches(`${path} is missing og:title`, Boolean(meta.ogTitle), true);
  catches(`${path} has wrong og:image`, meta.ogImage, expectedImage);
  catches(`${path} has wrong twitter:card`, meta.twitterCard, "summary_large_image");
  catches(`${path} has wrong twitter:image`, meta.twitterImage, expectedImage);
  catches(`${path} references a missing OG PNG`, existsSync(join(dist, new URL(expectedImage).pathname)), true);
  catches(`${path} logs an error, a warning or a hydration mismatch`, problems, []);
  await tab.close();
};

const tour = async () => {
  const { tab, problems } = await open(browser);
  await tab.goto(origin);
  await tab.click(".counter button");
  catches("the counter isn't hydrated", await tab.textContent(".counter"), "+11doubled: 2");

  await tab.evaluate(() => { window.sameDocument = true; });
  await tab.click('nav a[href="/examples"]');
  await tab.click('.grid a[href="/examples/stores"]');
  await tab.locator("#example li").first().getByRole("button", { name: "+" }).click();
  await tab.getByText("Total: $34").waitFor();
  await tab.click('.pills a[href="/examples/projections"]');
  await tab.locator("#example li").nth(17).click();
  await tab.getByText("on the last click: 2").waitFor();
  catches("a link reloads the page", await tab.evaluate(() => window.sameDocument), true);
  catches("the title doesn't follow the route", await tab.title(), "Selection · purs-solid");

  await tab.click('nav a[href="/docs"]');
  await tab.click('#toc a[href="#router"]');
  await tab.waitForFunction(() => Math.abs(document.getElementById("router").getBoundingClientRect().top - 80) < 5);
  await tab.route("https://pursuit.purescript.org/**", (route) => route.fulfill({ contentType: "text/html", body: "Pursuit" }));
  await tab.click('nav a[rel="external"]');
  await tab.waitForURL("https://pursuit.purescript.org/**");
  catches("a page logs an error or a warning", problems, []);
};

try {
  await Promise.all([...Object.entries(pages).map(checkPage), tour()]);
} finally {
  await browser.close();
  server.close();
}
report();
