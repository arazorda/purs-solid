#!/usr/bin/env node
// Run after spago build. Inspect source imports and declarations separately.
// Generated dictionaries can legitimately refer to Solid.Internal modules.
import { execFileSync } from "node:child_process";
import { existsSync, readFileSync, realpathSync } from "node:fs";
import { createHash } from "node:crypto";
import { join, resolve, sep } from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";

const registry = (node) =>
  node?.type === "Var" && node.value.identifier === "registry" &&
  node.value.moduleName?.join(".") === "Solid.Start.RequestEvent";

// A registry call receives an IsSymbol dictionary as its first argument.
// Follow local hoisted dictionary bindings; fail closed for unresolved dicts.
export function registryNames(core) {
  const decls = new Map();
  for (const decl of core.decls ?? []) {
    if (decl?.bindType === "NonRec" && decl.identifier) decls.set(decl.identifier, decl.expression);
    else if (decl?.bindType === "Rec") {
      for (const b of decl.binds ?? []) if (b.identifier) decls.set(b.identifier, b.expression);
    }
  }
  const resolveExpr = (expr, seen = new Set()) => {
    if (expr?.type === "Var" && !expr.value?.moduleName?.length && decls.has(expr.value.identifier) && !seen.has(expr.value.identifier)) {
      seen.add(expr.value.identifier);
      return resolveExpr(decls.get(expr.value.identifier), seen);
    }
    return expr;
  };
  const names = [];
  function walk(node, parent) {
    if (!node || typeof node !== "object") return;
    if (registry(node)) {
      const arg = parent?.abstraction === node ? resolveExpr(parent.argument) : null;
      const fields = arg?.argument?.value ?? arg?.value;
      const label = fields?.literalType === "ObjectLiteral" &&
        fields.value.find(([key]) => key === "reflectSymbol")?.[1]?.body?.value;
      names.push(label?.literalType === "StringLiteral" ? label.value : null);
    }
    for (const child of Object.values(node)) walk(child, node);
  }
  walk(core.decls);
  return names;
}

const forbidden = (name) => /^Solid\.Internal(?:\.|$)|(?:^|\.)Unsafe(?:\.|$)/.test(name);
const library = resolve(fileURLToPath(new URL("../src/", import.meta.url)));
const inside = (path, root) => resolve(path).startsWith(resolve(root) + sep);

// Only dictionary construction defines an instance. Reading or passing a
// dictionary (including compiler-generated method calls) is legitimate.
function instanceDeclarations(core) {
  const found = new Set();
  function walk(node) {
    if (!node || typeof node !== "object") return;
    if (node.type === "Var" && node.value.identifier.endsWith("$Dict")) {
      const mod = node.value.moduleName?.join(".");
      if (mod?.startsWith("Solid.") && !["Solid.DOM.AttrValue", "Solid.DOM.Aria"].includes(mod)) {
        found.add(mod + "." + node.value.identifier.slice(0, -5));
      }
    }
    for (const child of Object.values(node)) walk(child);
  }
  walk(core.decls);
  return found;
}

// Pin both halves of a reviewed adapter. A changed declaration or JS
// implementation needs a new review, even if its exported names stay the same.
export function adapterDigest(path) {
  const js = path.replace(/\.purs$/, ".js");
  return createHash("sha256").update(readFileSync(path)).update("\0")
    .update(existsSync(js) ? readFileSync(js) : "").digest("hex");
}

export function checkApplications(graph, roots, readCore, exists = existsSync, audit = null) {
  const violations = [];
  const declared = new Map();
  const covered = new Set();
  const visited = new Set();

  function visit(name, entry = false) {
    const mod = graph[name];
    if (visited.has(name)) return;
    if (!mod) {
      if (audit && !/^Prim(?:\.|$)/.test(name)) violations.push("Missing module " + name);
      return;
    }
    const { path, depends } = mod;
    const pkg = /(?:^|[\\/])\.spago[\\/]p[\\/]([^\\/]+)[\\/]/.exec(path)?.[1];
    const inPackage = (name) => !exists(path) || inside(realpathSync(path), join(".spago", "p", name));
    const isLibraryPackage = !!pkg && /^purs-solid-(?!unsafe(?:-|$))/.test(pkg) && inPackage(pkg);
    if (!entry && name.startsWith("Solid.") && (inside(path, library) || isLibraryPackage)) return;
    visited.add(name);

    // Installed dependencies have their own private FFI. Follow their public
    // re-exports without treating all of their implementation as app code.
    const external = !entry && !!pkg && (!audit || (audit.packages?.includes(pkg) && inPackage(pkg)));
    const core = readCore(name);
    const edges = new Set(Object.keys(core.reExports ?? {}));
    const adapter = audit?.adapters?.[name];
    const reviewed = adapter && adapter.reason?.trim() && adapter.sha256 === adapterDigest(path);
    if (adapter && !reviewed) violations.push(name + " needs adapter review");
    if (!external) {
      for (const dep of depends) edges.add(dep);
      if (audit && core.modulePath && resolve(core.modulePath) !== resolve(path))
        violations.push(name + " has mismatched compiler output");
    }
    for (const dep of edges) {
      if (reviewed && dep === "Solid.Unsafe" && adapter.unsafe && !core.reExports?.[dep]) continue;
      if (forbidden(dep)) violations.push(name + " -> " + dep);
      else visit(dep);
    }
    if (external) return;
    if (exists(path.replace(/\.purs$/, ".js")) || core.foreign?.length) {
      const names = JSON.stringify([...(core.foreign ?? [])].sort());
      if (!reviewed || JSON.stringify([...(adapter.foreign ?? [])].sort()) !== names)
        violations.push(name + " -> FFI");
    }
    for (const instance of instanceDeclarations(core)) violations.push(name + " defines protected instance " + instance);
    for (const key of registryNames(core)) {
      if (key === null) violations.push(name + " must declare a literal registry namespace");
      else if (declared.has(key)) violations.push(name + " duplicates registry " + key + " in " + declared.get(key));
      else declared.set(key, name);
    }
  }

  for (const [name, { path }] of Object.entries(graph)) {
    const matches = roots.filter((dir) => inside(path, dir));
    for (const root of matches) covered.add(root);
    if (matches.length) visit(name, true);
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

if (process.argv[1] && pathToFileURL(realpathSync(process.argv[1])).href === import.meta.url) {
  const args = process.argv.slice(2);
  if (args[0] === "check") args.shift();
  const strict = args.includes("--strict");
  const roots = args.filter((arg) => arg !== "--strict");
  const file = "purs-solid.audit.json";
  const audit = strict ? (existsSync(file) ? JSON.parse(readFileSync(file, "utf8")) : {}) : null;
  if (strict && (!audit || typeof audit !== "object" || !Array.isArray(audit.packages ?? [])))
    throw new Error("Invalid " + file);
  const failures = checkApplications(workspaceGraph(), roots.length ? roots : ["src"], readCore, existsSync, audit);
  if (failures.length) {
    console.error(failures.join("\n"));
    process.exitCode = 1;
  }
}
