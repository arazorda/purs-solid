// Prerenders every page of the site into `site/dist`, to hydrate in the browser.
// The code it shows is the `-- region name` blocks of compiled modules.
import { globSync, mkdirSync, readFileSync, writeFileSync } from "node:fs";
import { fileURLToPath } from "node:url";
import solid from "purs-solid/vite";
import { build } from "vite";

const root = fileURLToPath(new URL(".", import.meta.url));
const dist = `${root}dist`;
const server = `${root}../dist/site-ssr`;

const token = /("(?:\\.|[^"\\\n])*")|(--.*)|\b(module|import|where|do|let|in|case|of|if|then|else|forall|type|data|newtype|instance|class|derive|as)\b(?!:)|\b([A-Z][\w']*)\b|\b(\d+(?:\.\d+)?)\b/;
const kinds = ["str", "com", "kw", "ty", "num"];

const highlight = (source) => {
  const parts = source.split(token);
  return parts.flatMap((value, i) => (value ? [{ kind: kinds[(i % 6) - 1] ?? "", value }] : []));
};

const sources = globSync(["src/**/*.purs", "../examples/src/**/*.purs"], { cwd: root }).map((file) => readFileSync(`${root}${file}`, "utf8"));
const regions = sources.join("\n").matchAll(/^-- region (\S+)\n([^]*?)\n-- endregion$/gm);
const samples = Object.fromEntries(Array.from(regions, ([, name, source]) => [name, highlight(source.trim())]));

const config = {
  root,
  configFile: false,
  logLevel: "warn",
  plugins: [
    solid({ ssr: true, strict: { allow: ["Site.View"] } }),
    {
      name: "samples",
      resolveId: (id) => (id === "virtual:samples" ? `\0${id}` : null),
      load: (id) => (id === "\0virtual:samples" ? `export const samples = ${JSON.stringify(samples)}` : null),
    },
  ],
};

await build({ ...config, build: { outDir: dist, emptyOutDir: true } });
await build({ ...config, build: { outDir: server, emptyOutDir: true, ssr: `${root}../output/Site.Prerender/index.js` } });

const template = readFileSync(`${dist}/index.html`, "utf8");
const { pages } = await import(`${server}/index.js`);
for (const { path, html, head } of pages()) {
  mkdirSync(`${dist}${path}`, { recursive: true });
  writeFileSync(`${dist}${path}/index.html`, template.replace("<!--head-->", () => head).replace("<!--page-->", () => html));
}
