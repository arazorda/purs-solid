// A server-rendered page that the browser takes over, with and without compiled
// views.
import { join } from "node:path";
import { pathToFileURL } from "node:url";
import { bundle, checks, launch, open, rootDir, serve } from "../support.mjs";

const { catches, report } = checks("hydration");
const browser = await launch();

const checkHydration = async (compiled) => {
  const dist = join(rootDir, "dist", "hydration", compiled ? "compiled" : "runtime");
  const clientBundle = join(dist, "client", "client.js");
  const serverBundle = join(dist, "server", "server.mjs");
  await Promise.all([
    bundle("Examples.Hydration.Client", clientBundle, { compiled, hydratable: true }),
    bundle("Examples.Hydration.Server", serverBundle, { compiled, ssr: true }),
  ]);
  const { renderPage } = await import(pathToFileURL(serverBundle).href);
  const { html, fetches } = await renderPage();
  catches("the server loads an async value more than once", fetches, 3);
  catches("the page is sent before the async value is in it", html.includes("greeting from the server"), true);
  catches("the page is sent before the async store is in it", html.includes("store from the server"), true);
  catches("onSettled runs on the server", html.includes(">rendering<"), true);

  const { server, origin } = await serve({ "/": html, "/client.js": clientBundle });
  try {
    const { tab, problems } = await open(browser);
    await tab.goto(origin);
    await tab.waitForSelector("#app[data-hydrated]");

    const recreated = () => tab.$$eval("#app *", (all) => all.filter((el) => !el.__ssr).map((el) => el.outerHTML));
    catches("hydration recreates an element", await recreated(), []);
    catches("the browser loads the serialized value again", await tab.locator("#app[data-fetched]").count(), 0);
    catches("a serialized data constructor isn't decoded", await tab.textContent("#greeting"), "greeting from the server");
    catches("a serialized async store isn't hydrated", await tab.textContent("#store-title"), "store from the server");
    catches("createAsyncWithInitial doesn't settle to its serialized value", await tab.textContent("#initial-async"), "settled from the server");
    catches("onSettled doesn't run after hydration", await tab.textContent("#settled"), "settled");
    catches("a Nothing attribute is rendered on the server", await tab.getAttribute("#opt-attr", "title"), null);

    await tab.click("#increment");
    const button = await tab.$eval("#increment", (el) => [el.textContent, el.title, el.className]);
    catches("a hydrated element misses its handler, text, attribute or class", button, ["clicked 1 times", "count 1", "odd"]);
    await tab.click("#add");
    catches("a hydrated list recreates its rows or can't grow", await tab.$$eval("#items li", (rows) => rows.map((row) => [row.textContent, !!row.__ssr])), [["alpha", true], ["beta", true], ["gamma", false]]);
    await tab.click("#toggle");
    catches("a hydrated branch doesn't switch", await tab.textContent("#detail"), "shown");
    catches("a hydrated reactive Maybe attribute doesn't update", await tab.getAttribute("#opt-attr", "title"), "shown");
    catches("a hydrated SVG element has the wrong namespace", await tab.$eval("circle", (el) => el.namespaceURI), "http://www.w3.org/2000/svg");
    catches("the page logs an error, a warning or a hydration mismatch", problems, []);
  } finally {
    server.close();
  }
};

try {
  await Promise.all([true, false].map(checkHydration));
} finally {
  await browser.close();
}
report();
