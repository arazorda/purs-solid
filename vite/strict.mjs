// Finds what the types can't check in an app's PureScript, for `strict`. It
// reads the sources, because the compilers inline these functions.
import { existsSync, readFileSync, statSync } from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

const library = fileURLToPath(new URL("../src/", import.meta.url));
const unchecked = /\bforeign\s+import\s+(?!data\b)\w+|\bSolid\.Internal\b[\w.]*|\b(?:liftSetup|untrack|unsafe[A-Z]\w*)/g;
const textAndComments = /"""[\s\S]*?"""|"(?:\\[\s\S]|[^"\\])*"|(?<![\w'])'(?:\\.|[^'\\\n])'|\{-[\s\S]*?-\}|--+(?![!#$%&*+./<=>?@\\^|~:-]).*$/gm;

export const strictChecker = (allow = []) => {
  const databases = new Map();
  // The source files of each module, which `purs` keeps next to its output.
  const readDatabase = (root) => {
    const file = path.join(root, "output", "cache-db.json");
    if (!existsSync(file)) throw new Error(`purs-solid/vite: strict needs ${file}, which spago build writes`);
    const { mtimeMs } = statSync(file);
    if (databases.get(root)?.mtimeMs !== mtimeMs) databases.set(root, { mtimeMs, modules: JSON.parse(readFileSync(file, "utf8")) });
    return databases.get(root).modules;
  };

  // Follows imports in the source, so a module that was inlined is still read.
  return (root, entry) => {
    const modules = readDatabase(root);
    const problems = [];
    const seen = new Set();
    const visit = (module) => {
      if (seen.has(module)) return;
      seen.add(module);
      const file = Object.keys(modules[module] ?? {}).find((name) => name.endsWith(".purs"));
      if (!file || /(^|[\\/])(\.spago|node_modules)[\\/]/.test(file) || path.resolve(root, file).startsWith(library)) return;
      const source = readFileSync(path.resolve(root, file), "utf8").replace(textAndComments, (match) => match.replace(/[^\n]/g, " "));
      if (!allow.includes(module)) {
        for (const { 0: found, index } of source.matchAll(unchecked)) problems.push(`  ${file}:${source.slice(0, index).split("\n").length} ${found}`);
      }
      for (const [, imported] of source.matchAll(/^import\s+([\w.']+)/gm)) visit(imported);
    };
    visit(entry);
    if (problems.length > 0) {
      throw new Error(`purs-solid/vite: strict found code that the types can't check:\n${problems.join("\n")}\nOnce you have reviewed a module, list it in strict: { allow: ["My.Module"] }.`);
    }
  };
};
