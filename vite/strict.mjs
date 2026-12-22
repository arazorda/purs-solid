// Finds what the types can't check in an app's PureScript. It
// reads the sources, because the compilers inline these functions.
import { existsSync, readFileSync, statSync } from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

const library = fileURLToPath(new URL("../src/", import.meta.url));
const unchecked = /\bforeign\s+import\s+(?!data\b)\w+|\bSolid\.Internal\b[\w.]*|\b(?:liftSetup|untrack|unsafe[A-Z]\w*)/g;
const textAndComments = /"""[\s\S]*?"""|"(?:\\[\s\S]|[^"\\])*"|(?<![\w'])'(?:\\.|[^'\\\n])'|\{-[\s\S]*?-\}|--+(?![!#$%&*+./<=>?@\\^|~:-]).*$/gm;

// Reads a file again only when it changed.
const cached = (read) => {
  const results = new Map();
  return (file) => {
    const { mtimeMs } = statSync(file);
    if (results.get(file)?.mtimeMs !== mtimeMs) results.set(file, { mtimeMs, result: read(file) });
    return results.get(file).result;
  };
};

const scan = (file) => {
  const source = readFileSync(file, "utf8").replace(textAndComments, (match) => match.replace(/[^\n]/g, " "));
  return {
    found: [...source.matchAll(unchecked)].map(({ 0: text, index }) => `${source.slice(0, index).split("\n").length} ${text}`),
    imports: [...source.matchAll(/^import\s+([\w.']+)/gm)].map(([, module]) => module),
  };
};

export const strictChecker = (allow = []) => {
  const readSource = cached(scan);
  // The source files of each module, which `purs` keeps next to its output.
  const readDatabase = cached((file) => JSON.parse(readFileSync(file, "utf8")));

  // Follows imports in the source, so a module that was inlined is still read.
  return (root, entry) => {
    const database = path.join(root, "output", "cache-db.json");
    if (!existsSync(database)) throw new Error(`purs-solid/vite: strict needs ${database}, which spago build writes`);
    const modules = readDatabase(database);
    const problems = [];
    const seen = new Set();
    const visit = (module) => {
      if (seen.has(module)) return;
      seen.add(module);
      const file = Object.keys(modules[module] ?? {}).find((name) => name.endsWith(".purs"));
      if (!file || /(^|[\\/])(\.spago|node_modules)[\\/]/.test(file) || path.resolve(root, file).startsWith(library)) return;
      const { found, imports } = readSource(path.resolve(root, file));
      if (!allow.includes(module)) problems.push(...found.map((text) => `  ${file}:${text}`));
      imports.forEach(visit);
    };
    visit(entry);
    if (problems.length > 0) {
      throw new Error(`purs-solid/vite: found code that the types can't check:\n${problems.join("\n")}\nOnce you have reviewed a module, list it in the plugin's options: strict: { allow: ["My.Module"] }.`);
    }
  };
};
