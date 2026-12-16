// npm run build:site [-- --no-api]
//
// Compiles the site's views with `purs-solid/vite` for both SSR and browser
// hydration, prerenders `/` and `/docs` to static HTML with `Solid.Router` and
// `Solid.Meta`, and adds the API reference (`spago docs`) under `api/`.
// Code samples are `-- region name` … `-- endregion` blocks of site/src, so
// everything the pages show has been compiled.

import { cpSync, mkdirSync, readFileSync, readdirSync, rmSync, writeFileSync } from "node:fs";
import { join } from "node:path";
import { argv, env } from "node:process";
import { pathToFileURL } from "node:url";
import { rootDir, run } from "../test/support.mjs";

const siteDir = join(rootDir, "site");
const outDir = join(siteDir, "dist");
const viteConfig = join(siteDir, "vite.config.mjs");

const sources = (dir, ext) =>
  readdirSync(dir, { withFileTypes: true }).flatMap((entry) =>
    entry.isDirectory() ? sources(join(dir, entry.name), ext) : entry.name.endsWith(ext) ? [join(dir, entry.name)] : []
  );

const regions = new Map();
const collectRegions = (files, lang, startRe, endRe) => {
  for (const file of files) {
    let current = null;
    for (const line of readFileSync(file, "utf8").split("\n")) {
      const start = line.match(startRe);
      if (start) current = { name: start[1], lang, lines: [] };
      else if (endRe.test(line)) {
        if (regions.has(current.name)) throw new Error(`region ${current.name} is defined twice`);
        regions.set(current.name, { lang: current.lang, lines: current.lines });
        current = null;
      } else if (current) current.lines.push(line);
    }
  }
};

collectRegions(sources(join(siteDir, "src"), ".purs"), "purs", /^\s*-- region (\S+)$/, /^\s*-- endregion$/);
collectRegions(sources(join(rootDir, "examples", "src"), ".purs"), "purs", /^\s*-- region (\S+)$/, /^\s*-- endregion$/);
collectRegions(sources(join(siteDir, "samples"), ".tsx"), "tsx", /^\s*\/\/ region (\S+)$/, /^\s*\/\/ endregion$/);

const dedent = (lines) => {
  const indent = Math.min(...lines.filter((line) => line.trim()).map((line) => line.match(/^ */)[0].length));
  return lines.map((line) => line.slice(indent)).join("\n").trim();
};

const tokenByLang = {
  purs: /("""[\s\S]*?"""|"(?:\\.|[^"\\\n])*")|(--.*)|\b(module|import|where|do|let|in|case|of|if|then|else|forall|type|data|newtype|instance|class|derive|as)\b|\b([A-Z][\w']*)\b|\b(\d+(?:\.\d+)?)\b/g,
  tsx: /(`(?:\\.|[^`\\])*`|"(?:\\.|[^"\\\n])*"|'(?:\\.|[^'\\\n])*')|(\/\/.*|\/\*[\s\S]*?\*\/)|\b(function|const|let|var|return|async|await|import|export|from|interface|type|as|if|else|new|typeof|void|true|false|null|undefined)\b|\b([A-Z][\w]*)\b|\b(\d+(?:\.\d+)?)\b/g,
};
const kinds = ["str", "com", "kw", "ty", "num"];

const highlight = (source, lang = "purs") => {
  const tokens = [];
  let last = 0;
  for (const match of source.matchAll(tokenByLang[lang])) {
    if (match.index > last) tokens.push({ kind: "", value: source.slice(last, match.index) });
    const kind = kinds[match.slice(1).findIndex((group) => group !== undefined)];
    tokens.push({ kind, value: match[0] });
    last = match.index + match[0].length;
  }
  if (last < source.length) tokens.push({ kind: "", value: source.slice(last) });
  return tokens;
};

const snippetMap = Array.from(regions, ([name, region]) => ({
  name,
  tokens: highlight(dedent(region.lines), region.lang),
}));

// Compile SSR prerender module with Solid's compiled-view transform.
env.SITE_TARGET = "server";
run("vite", ["build", "--config", viteConfig]);
delete env.SITE_TARGET;

const { render } = await import(pathToFileURL(join(rootDir, "dist", "site-ssr", "prerender.mjs")).href);
const pages = render(snippetMap)();

const icon = `data:image/svg+xml,${encodeURIComponent('<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 32 32"><rect width="32" height="32" rx="7" fill="#2c5f9e"/><text x="16" y="23" font-family="monospace" font-size="20" font-weight="700" text-anchor="middle" fill="#fff">λ</text></svg>')}`;

const document = ({ fallbackTitle, route, hydration, snippetsScript }) => {
  const titleTag = /<title[\s>]/.test(route.head) ? "" : `\n<title>${fallbackTitle}</title>`;
  return `<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">${titleTag}
<link rel="icon" href="${icon}">
<link rel="stylesheet" href="/style.css">
${route.head}
${hydration}
</head>
<body>
<div id="app">${route.html}</div>
<script id="site-snippets" type="application/json">${snippetsScript}</script>
<script type="module" src="/client.js"></script>
</body>
</html>
`;
};

rmSync(outDir, { recursive: true, force: true });
cpSync(join(siteDir, "style.css"), join(outDir, "style.css"));

const writeRoute = (segments, fallbackTitle, route) => {
  const dir = segments.length ? join(outDir, ...segments) : outDir;
  mkdirSync(dir, { recursive: true });
  writeFileSync(
    join(dir, "index.html"),
    document({
      fallbackTitle,
      route,
      hydration: pages.hydration,
      snippetsScript: pages.snippetsScript,
    })
  );
};

writeRoute([], "purs-solid: Solid 2 for PureScript", pages.landing);
writeRoute(["docs"], "Docs · purs-solid", pages.docs);
writeRoute(["examples"], "Examples · purs-solid", pages.examples);
writeRoute(["examples", "todo"], "TodoMVC · Examples · purs-solid", pages.exTodo);
writeRoute(["examples", "async"], "Async · Examples · purs-solid", pages.exAsync);
writeRoute(["examples", "stores"], "Draft Stores · Examples · purs-solid", pages.exStores);
writeRoute(["examples", "projections"], "Projections · Examples · purs-solid", pages.exProjections);
writeRoute(["examples", "actions"], "Optimistic Actions · Examples · purs-solid", pages.exActions);
writeRoute(["examples", "sierpinski"], "Sierpinski · Examples · purs-solid", pages.exSierpinski);

// Compile hydrated client bundle with Solid's compiled-view transform.
env.SITE_TARGET = "client";
run("vite", ["build", "--config", viteConfig]);
delete env.SITE_TARGET;

if (!argv.includes("--no-api")) {
  run("spago", ["docs"]);
  cpSync(join(rootDir, "generated-docs", "html"), join(outDir, "api"), { recursive: true });
  const modules = new Set(readdirSync(join(outDir, "api")));
  for (const [, file] of pages.docs.html.matchAll(/href="\/api\/([^"]+\.html)"/g)) {
    if (!modules.has(file)) throw new Error("Missing API documentation for " + file);
  }
}

console.log(`[site] ${regions.size} samples, pages written to ${outDir}`);
