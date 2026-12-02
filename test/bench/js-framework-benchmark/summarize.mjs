// Summarizes js-framework-benchmark results as Markdown tables, the way Effect UI's
// benchmark reports them.
//
//   node test/bench/js-framework-benchmark/summarize.mjs <results dir>...
//
// The values of every directory are pooled; a cell is their median. CPU times come
// from the trace in ms: `total` from the click to the end of paint, `script` the
// JavaScript in it. `vs vanilla` is the unweighted geometric mean, over the nine CPU
// benchmarks, of each framework's median over vanillajs's.

import { readdirSync, readFileSync } from "node:fs";
import { join } from "node:path";
import { argv } from "node:process";

const dirs = argv.slice(2);
if (dirs.length === 0) throw new Error("usage: summarize.mjs <results dir>...");

const order = ["vanillajs", "purs-solid", "solid-next", "effect-ui", "foldkit", "react-hooks", "vue", "svelte", "solid"];
const cpu = {
  "01_run1k": "create 1,000 rows",
  "02_replace1k": "replace 1,000 rows",
  "03_update10th1k_x16": "update every 10th row",
  "04_select1k": "select row",
  "05_swap1k": "swap rows",
  "06_remove-one-1k": "remove row",
  "07_create10k": "create 10,000 rows",
  "08_create1k-after1k_x2": "append 1,000 rows",
  "09_clear1k_x8": "clear 1,000 rows",
};
const other = {
  "21_ready-memory": "ready memory (MB)",
  "22_run-memory": "run memory (MB)",
  "25_run-clear-memory": "create/clear 5 times (MB)",
  "41_size-uncompressed": "uncompressed size (kB)",
  "42_size-compressed": "compressed size (kB)",
  "43_first-paint": "first paint (ms)",
};

const values = new Map();
const versions = new Map();
for (const dir of dirs) {
  for (const file of readdirSync(dir).filter((file) => file.endsWith(".json"))) {
    const result = JSON.parse(readFileSync(join(dir, file), "utf8"));
    const framework = order.find((f) => result.framework === `${f}-keyed` || result.framework.startsWith(`${f}-v`));
    if (framework === undefined) continue;
    versions.set(framework, result.framework);
    for (const [key, { values: xs }] of Object.entries(result.values)) {
      const id = `${key}/${result.benchmark}/${framework}`;
      values.set(id, [...(values.get(id) ?? []), ...xs]);
    }
  }
}

const median = (xs) => {
  const sorted = [...xs].sort((a, b) => a - b);
  const mid = Math.floor(sorted.length / 2);
  return sorted.length % 2 ? sorted[mid] : (sorted[mid - 1] + sorted[mid]) / 2;
};
const frameworks = order.filter((f) => versions.has(f));
const cell = (key, benchmark, f) => {
  const xs = values.get(`${key}/${benchmark}/${f}`);
  return xs === undefined ? NaN : median(xs);
};
const format = (x) => (Number.isNaN(x) ? "" : x >= 100 ? x.toFixed(0) : x.toFixed(1));
const vsVanilla = (key, f) => {
  const ratios = Object.keys(cpu).map((b) => cell(key, b, f) / cell(key, b, "vanillajs"));
  return ratios.some(Number.isNaN) ? "" : `**${Math.exp(ratios.reduce((sum, r) => sum + Math.log(r), 0) / ratios.length).toFixed(2)}**`;
};
const row = (cells) => `| ${cells.join(" | ")} |`;
const table = (title, rows) => [row([title, ...frameworks]), row(["---", ...frameworks.map(() => "---:")]), ...rows].join("\n");

for (const key of ["script", "total"]) {
  console.log(
    `${table(`CPU, ${key} (ms)`, [
      ...Object.entries(cpu).map(([b, label]) => row([label, ...frameworks.map((f) => format(cell(key, b, f)))])),
      row(["**vs vanilla**", ...frameworks.map((f) => vsVanilla(key, f))]),
    ])}\n`
  );
}
console.log(`${table("Memory and size", Object.entries(other).map(([b, label]) => row([label, ...frameworks.map((f) => format(cell("DEFAULT", b, f)))])))}\n`);
console.log(`Versions: ${frameworks.map((f) => versions.get(f)).join(", ")}`);
