#!/usr/bin/env node
// Run after spago build. Inspect source imports and declarations separately.
// Generated dictionaries can legitimately refer to Solid.Internal modules.
import { execFileSync } from "node:child_process";
import { existsSync, readFileSync } from "node:fs";
import { join, resolve, sep } from "node:path";
import { pathToFileURL } from "node:url";

const registry = (node) =>
  node?.type === "Var" && node.value.identifier === "registry" &&
  node.value.moduleName?.join(".") === "Solid.Start.RequestEvent";

// A registry call receives an IsSymbol dictionary as its first argument.
// Fail closed for an unresolved dictionary or a bare higher-order reference.
export function registryNames(core) {
  const names = [];
  function walk(node, parent) {
    if (!node || typeof node !== "object") return;
    if (registry(node)) {
      const fields = parent?.abstraction === node && parent.argument?.argument?.value;
      const label = fields?.literalType === "ObjectLiteral" &&
        fields.value.find(([key]) => key === "reflectSymbol")?.[1]?.body?.value;
      names.push(label?.literalType === "StringLiteral" ? label.value : null);
    }
    for (const child of Object.values(node)) walk(child, node);
  }
  walk(core.decls);
  return names;
}

export function checkApplications(graph, roots, readCore, exists = existsSync) {
  const violations = [];
  const declared = new Map();
  const covered = new Set();
  for (const [name, { path, depends }] of Object.entries(graph)) {
    const matches = roots.filter((dir) => resolve(path).startsWith(resolve(dir) + sep));
    if (!matches.length) continue;
    for (const root of matches) covered.add(root);
    for (const dep of depends) {
      if (/^Solid\.Internal(?:\.|$)|(?:^|\.)Unsafe(?:\.|$)/.test(dep)) violations.push(name + " -> " + dep);
    }
    if (exists(path.replace(/\.purs$/, ".js"))) violations.push(name + " -> FFI");
    if (!depends.includes("Solid.Start.RequestEvent")) continue;
    for (const key of registryNames(readCore(name))) {
      if (key === null) violations.push(name + " must declare a literal registry namespace");
      else if (declared.has(key)) violations.push(name + " duplicates registry " + key + " in " + declared.get(key));
      else declared.set(key, name);
    }
  }
  for (const root of roots) if (!covered.has(root)) violations.push("No application modules in " + root);
  return violations.sort();
}

export function workspaceGraph() {
  const run = (bin, args) => JSON.parse(execFileSync(bin, args, {
    encoding: "utf8", maxBuffer: 32 * 1024 * 1024, stdio: ["ignore", "pipe", "inherit"],
  }));
  return run("purs", ["graph", ...run("spago", ["sources", "--json"])]);
}

export const readCore = (name) => JSON.parse(readFileSync(join("output", name, "corefn.json"), "utf8"));

if (process.argv[1] && pathToFileURL(resolve(process.argv[1])).href === import.meta.url) {
  const roots = process.argv.slice(2);
  const failures = checkApplications(workspaceGraph(), roots.length ? roots : ["src"], readCore);
  if (failures.length) {
    console.error(failures.join("\n"));
    process.exitCode = 1;
  }
}
