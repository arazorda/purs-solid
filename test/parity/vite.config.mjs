import { fileURLToPath } from "node:url";
import { defineConfig } from "vite";
import solid from "@solidjs/vite-plugin";
import { pursViews } from "../../vite/compile.mjs";

const here = (path) => fileURLToPath(new URL(path, import.meta.url));

// PARITY_EXAMPLE: async | stores | projections | actions | sierpinski | todomvc
// PARITY_VARIANT: solid-tsx | purs-runtime | purs-compiled
const example = process.env.PARITY_EXAMPLE;
const variant = process.env.PARITY_VARIANT;

const modules = {
  async: "Examples.SolidSite.Async",
  stores: "Examples.SolidSite.Stores",
  projections: "Examples.SolidSite.Projections",
  actions: "Examples.SolidSite.Actions",
  sierpinski: "Examples.SolidSite.Sierpinski",
  todomvc: "Examples.TodoMVC",
};

const isSolid = variant === "solid-tsx";
const isCompiled = variant === "purs-compiled";

const entryPlugin = () => ({
  name: "parity-purs-entry",
  resolveId(id) {
    if (id === "\0parity-entry.js") return id;
  },
  load(id) {
    if (id === "\0parity-entry.js") {
      if (example === "todomvc") {
        return [
          `import { todoApp } from ${JSON.stringify(here(`../../output/${modules[example]}/index.js`))};`,
          `import { element } from ${JSON.stringify(here("../../output/Solid.Component/index.js"))};`,
          `import { mountAt } from ${JSON.stringify(here("../../output/Solid.Web/index.js"))};`,
          `mountAt("app")(element(todoApp)({}))();`,
        ].join("\n");
      }
      return `import { main } from ${JSON.stringify(here(`../../output/${modules[example]}/index.js`))};\nmain();\n`;
    }
  },
});

export default defineConfig({
  root: here("."),
  logLevel: "warn",
  plugins: isSolid
    ? [solid()]
    : isCompiled
      ? [entryPlugin(), pursViews({ generate: "dom", hydratable: false })]
      : [entryPlugin()],
  resolve: {
    conditions: ["browser", "development"],
  },
  define: { "process.env.NODE_ENV": JSON.stringify("development") },
  build: {
    outDir: here(`../../dist/parity/${example}/${variant}`),
    emptyOutDir: true,
    minify: false,
    modulePreload: false,
    rollupOptions: {
      input: isSolid ? here(`./reference/${example}.tsx`) : "\0parity-entry.js",
      output: { format: "es", entryFileNames: "app.js", codeSplitting: false },
    },
  },
});
