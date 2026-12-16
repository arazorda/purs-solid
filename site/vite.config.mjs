import { fileURLToPath } from "node:url";
import { defineConfig } from "vite";
import { pursViews } from "../vite/compile.mjs";

const here = (path) => fileURLToPath(new URL(path, import.meta.url));
const server = process.env.SITE_TARGET === "server";

export default defineConfig({
  root: here("."),
  logLevel: "warn",
  plugins: [pursViews(server ? { generate: "ssr", hydratable: true } : { generate: "dom", hydratable: true })],
  resolve: server ? {} : { conditions: ["browser"] },
  build: {
    outDir: server ? here("../dist/site-ssr") : here("./dist"),
    emptyOutDir: server,
    minify: !server,
    modulePreload: false,
    ssr: server ? here("../output/Site.Prerender/index.js") : undefined,
    rollupOptions: server
      ? { output: { format: "es", entryFileNames: "prerender.mjs" } }
      : {
          input: here("./client-entry.js"),
          output: { format: "es", entryFileNames: "client.js", chunkFileNames: "chunks/[name]-[hash].js" },
        },
  },
});
