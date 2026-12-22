// Code with a bug that the types must reject. Each case is a module of its own,
// all compiled in one `purs` run against the built library.
import { execFileSync } from "node:child_process";
import { cpSync, mkdtempSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { checks, rootDir } from "../support.mjs";

const { catches, report } = checks("types");

const imports = `import Prelude
import Data.DateTime (DateTime)
import Data.Maybe (Maybe(..))
import Data.Tuple.Nested (type (/\\))
import Effect (Effect)
import Effect.Aff (Aff)
import Solid.Async as Async
import Solid.Component as Component
import Solid.Component.JS as JS
import Solid.Control as C
import Solid.DOM as DOM
import Solid.DOM.HTML as H
import Solid.DOM.SVG as S
import Solid.JSX (JSX, text)
import Solid.Meta as Meta
import Solid.Reactivity as Reactivity
import Solid.Router as Router
import Solid.Router.Action as FormAction
import Solid.Router.Query as Query
import Solid.Sanitize as Sanitize
import Solid.Setup (Setup)
import Solid.Signal (Accessor, Async, Setter)
import Solid.Signal as Signal
import Solid.Start.RequestEvent as Request
import Solid.Start.Response as Response
import Solid.Start.ServerFunction as Server
import Solid.Store as Store
import Web.HTML.HTMLDivElement (HTMLDivElement)
import Web.XHR.FormData (FormData)
`;

// The bug, the type and the expression that has it, and a part of the error.
const rejected = [
  ["a value that is still loading is shown as if it were there", "Async String -> JSX", `text`, "Could not match type Async String"],
  ["an async value is read in an event handler", "Async Int -> Effect Int", `Signal.get`, "Async"],
  ["a pending async store is read", "Store.AsyncStore { n :: Int } -> Accessor Int", `\\s -> Store.value (Store.focus @"n" s)`, "Async"],
  ["a signal is written with another type's setter", "Setter Int -> Effect Unit", `\\s -> Signal.set s "1"`, "Could not match type String with type Int"],
  ["an effect runs while a memo computes", "Accessor Int -> (Int -> Effect Int) -> Accessor Int", `\\a f -> a >>= f`, "Could not match type Effect"],
  ["a signal is written during setup without lifting it", "Setter Int -> Setup Unit", `\\s -> Signal.set s 1`, "MonadEffect"],
  ["a component reads an accessor once instead of tracking it", "Accessor Int -> Setup Int", `Signal.get`, "Could not match type Effect"],
  ["a hook is called outside of setup", "Effect Unit", `Reactivity.createEffect_ (pure 1 :: Accessor Int) \\_ -> pure unit`, "Could not match type Setup"],
  ["an option is misspelt", "Setup (Accessor Int /\\ Setter Int)", `Signal.createSignalWith { nme: "count" } 0`, "nme"],
  ["createRenderEffectWith accepts onError", "Accessor Int -> Setup Unit", `\\a -> Reactivity.createRenderEffectWith { onError: \\_ -> pure unit } a \\_ -> pure (pure unit)`, "onError"],

  ["an attribute is misspelt", "JSX", `H.div { idd: "x" } []`, "idd"],
  ["an attribute is on an element that doesn't have it", "JSX", `H.div { href: "/" } []`, "href"],
  ["an attribute gets the wrong type", "JSX", `H.input { disabled: "true" }`, "Boolean"],
  ["an optional attribute gets the wrong type", "JSX", `H.div { title: Just 1 } []`, "String"],
  ["a nested Maybe is accepted for an attribute", "JSX", `H.div { title: Just (Just "x") } []`, "String"],
  ["an optional aria attribute gets the wrong type", "JSX", `H.div { "aria-hidden": Just "true" } []`, "Boolean"],
  ["an SVG numeric attribute gets a boolean", "JSX", `S.circle { r: true } []`, "SvgValue"],
  ["an optional SVG numeric attribute gets a boolean", "JSX", `S.circle { r: Just true } []`, "SvgValue"],
  ["a void element gets children", "JSX", `H.br {} []`, "JSX"],
  ["an event is misspelt", "JSX", `H.button { onCLick: \\_ -> pure unit } []`, "onCLick"],
  ["a handler expects another event", "(Int -> Effect Unit) -> JSX", `\\f -> H.button { onClick: f } []`, "MouseEvent"],
  ["a handler returns a request that nobody starts", "Aff Unit -> JSX", `\\a -> H.button { onClick: \\_ -> a } []`, "Could not match type Aff"],
  ["an aria attribute is misspelt", "JSX", `H.div { "aria-labeledby": "x" } []`, "aria-labeledby"],
  ["an aria flag is a string", "JSX", `H.div { "aria-hidden": "true" } []`, "Boolean"],
  ["a class toggle isn't a boolean", "JSX", `H.div { class: { done: "yes" } } []`, "Boolean"],
  ["a ref expects another element", "(HTMLDivElement -> Effect Unit) -> JSX", `\\f -> H.input { ref: f }`, "HTMLInputElement"],
  ["untrusted text is inserted as HTML", "JSX", `H.div { innerHTML: "<b>" } []`, "TrustedHtml"],
  ["untrusted text is inserted as a frame's document", "JSX", `H.iframe { srcDoc: "<b>" } []`, "TrustedHtml"],
  ["untrusted text is inserted into a script", "JSX", `Meta.script {} "alert(1)"`, "TrustedHtml"],
  ["a meta attribute is misspelt", "JSX", `Meta.meta { propery: "og:title", content: "x" }`, "propery"],
  ["a router preloadLinks option takes a boolean", "Effect Router.Router", `Router.createRouter { routes: [], preloadLinks: true }`, "LinkPreload"],
  ["a JS component gets a prop it doesn't have", "JS.JsComponent (value :: Int) -> JSX", `\\c -> JS.jsElement c { valeu: 1 }`, "valeu"],
  ["an exported JS component is passed to jsElement", "({ label :: String } -> JSX) -> JSX", `\\c -> JS.jsElement (JS.toJsComponent c) { label: "x" }`, "ExportedJsComponent"],

  ["a list row treats its current item as fixed", "Accessor (Array { id :: Int }) -> JSX", `\\xs -> C.forEachBy _.id xs \\row -> text (show row.id)`, "Accessor"],
  ["a store path names a field that isn't there", "Store.Store { n :: Int } -> Accessor Int", `\\s -> Store.value (Store.focus @"m" s)`, "m"],
  ["a store update gets another type", "Store.Update { n :: Int }", `Store.at @"n" (Store.set "1")`, "Int"],
  ["rows are reconciled by a field that they don't have", "Store.Update (Array { id :: Int })", `Store.reconcile @"key" []`, "key"],

  ["a link leaves out a param", "String", `Router.href @"/users/:id" {}`, "id"],
  ["a link passes a param that the path doesn't have", "String", `Router.href @"/users" { id: "1" }`, "id"],
  ["a page treats an optional param as always there", "Router.Route", `Router.route @"/users/:id?" \\params -> text (_.id <$> params)`, "Maybe"],
  ["a path names a param twice", "Router.Route", `Router.route @"/:id/:id" \\_ -> text ""`, "Lacks"],
  ["a path has a param without a name", "Router.Route", `Router.route @"/users/:" \\_ -> text ""`, "A route param needs a name"],

  ["a server function takes a value that can't be sent", "Server.ServerFunction Server.Read (Int -> Int) Int", `Server.serverQuery \\f -> pure (f 1)`, "EncodeJson"],
  ["a server function is called with another type", "Server.ServerFunction Server.Write Int Int -> Aff Int", `\\f -> Server.call f "1"`, "Int"],
  ["call is used directly on a Reply-returning server function", "Server.ServerFunction Server.Write Int (Response.Reply Int) -> Aff (Response.Reply Int)", `\\f -> Server.call f 1`, "callReply"],
  ["callReply is used on a Read server function", "Server.ServerFunction Server.Read Int (Response.Reply Int) -> Aff (Maybe Int)", `\\f -> Server.callReply f 1`, "Read"],
  ["a mutation is cached and sent as a GET, which any site can link to", "Server.ServerFunction Server.Write Int Int -> Query.Query Int Int", `Query.queryServer`, "Could not match type Write with type Read"],
  ["a form submits to a function that only reads", "Server.ServerFunction Server.Read FormData (Response.Reply Int) -> FormAction.FormAction Int", `FormAction.serverFormAction`, "Read"],
  ["a Just Nothing arrives as Nothing", "Server.ServerFunction Server.Read Int (Array { note :: Maybe (Maybe Int) })", `Server.serverQuery \\_ -> pure []`, "Can't send a Maybe inside a Maybe"],
  ["a visitor's HTML is trusted by the server", "Server.ServerFunction Server.Write { html :: DOM.TrustedHtml } Int", `Server.serverMutation \\_ -> pure 1`, "The browser can't send TrustedHtml"],
  ["a query's argument has another type", "Query.Query Int String -> Effect Unit", `\\q -> Query.prefetch q "1"`, "Int"],
  ["useQueryWith accepts an ssr override", "Query.Query Int String -> Setup (Async String /\\ Effect Unit)", `\\q -> Query.useQueryWith { ssr: Async.onClient } q (pure 1)`, "ssr"],
  ["a cookie option is misspelt", "Request.RequestEvent -> Effect Unit", `Request.setCookie { httponly: true } "a" "b"`, "httponly"],
  ["deleteCookie accepts maxAge", "Request.RequestEvent -> Effect Unit", `Request.deleteCookie { maxAge: 1 } "a"`, "maxAge"],
  ["deleteCookie accepts expires", "DateTime -> Request.RequestEvent -> Effect Unit", `\\d -> Request.deleteCookie { expires: d } "a"`, "expires"],
  ["a sanitizeWith option is misspelt", "String -> DOM.TrustedHtml", `Sanitize.sanitizeWith { badOpt: [] }`, "badOpt"],
  ["a server value that can't be sent is marked as serialized", "Async.AsyncSsr (Effect Unit)", `Async.serialized`, "EncodeJson"],
];

const dir = mkdtempSync(join(tmpdir(), "purs-solid-types-"));
try {
  const bin = (name) => join(rootDir, "node_modules", ".bin", name);
  const options = { cwd: rootDir, encoding: "utf8", stdio: ["ignore", "pipe", "ignore"] };
  const sources = JSON.parse(execFileSync(bin("spago"), ["sources", "-p", "purs-solid", "--json"], options)).filter((glob) => !glob.startsWith("test/"));
  cpSync(join(rootDir, "output"), join(dir, "output"), { recursive: true });
  rejected.forEach(([, type, expression], i) => {
    writeFileSync(join(dir, `Rejected${i}.purs`), `module Types.Rejected${i} where\n${imports}\nx :: ${type}\nx = ${expression}\n`);
  });

  let output = "";
  try {
    execFileSync(bin("purs"), ["compile", "--json-errors", ...sources, join(dir, "*.purs"), "-o", join(dir, "output")], options);
  } catch (error) {
    output = error.stdout;
  }
  const errors = new Map();
  for (const { moduleName, errorCode, message } of JSON.parse(output || '{"errors":[]}').errors) {
    if (!moduleName?.startsWith("Types.") || /Parsing|Unknown/.test(errorCode)) throw new Error(`${moduleName}: ${message}`);
    errors.set(moduleName, message.replace(/\s+/g, " "));
  }
  rejected.forEach(([bug, , , fragment], i) => {
    const error = errors.get(`Types.Rejected${i}`) ?? "";
    catches(bug, error.includes(fragment) ? "rejected" : error || "it compiles", "rejected");
  });
} finally {
  rmSync(dir, { recursive: true, force: true });
}
report();
