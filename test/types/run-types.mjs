// Public API examples the type checker must accept or reject. Each rejected case is
// its own module, compiled in one `purs` run against the built library.
import { execFileSync } from "node:child_process";
import { cpSync, existsSync, readFileSync, mkdtempSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { checks, rootDir } from "../support.mjs";

import { adapterDigest, checkApplications, readCore, workspaceGraph } from "../../scripts/check-safe.mjs";

const { expect, report } = checks("types");

const imports = `import Prelude
import Data.Tuple.Nested ((/\\), type (/\\))
import Data.Maybe (Maybe)
import Data.Nullable (Nullable)
import Data.Argonaut.Core (Json)
import Data.Either (Either)
import Data.Generic.Rep (class Generic)
import Solid.KeyedArray (KeyedArray, DuplicateKey)
import Solid.KeyedArray as Keyed
import Solid.Codec as Codec
import Solid.Start.RequestEvent as Request
import Solid.Start.ServerFunction as Server
import Solid.Start.Mutation as Mutation
import Solid.Revision as Revision
import Solid.Application as App
import Solid.Render as Render
import Solid.Router as Router
import Solid.Router.Action as RouterAction
import Solid.Router.Query as Query
import Data.Newtype (class Newtype)
import Safe.Coerce (coerce)
import Effect (Effect)
import Effect.Aff (Aff, Milliseconds(..))
import Effect.Class (liftEffect)
import Effect.Aff.Class (liftAff)
import Solid.Async as Async
import Solid.Async (createAsync)
import Solid.Setup (Setup, SetupFor)
import Solid.Setup as Setup
import Solid.Start.Response as Response
import Solid.Root as Root
import Solid.Browser as Browser
import Solid.Event as Event
import Solid.Scope as Scope
import Solid.Owned as Owned
import Solid.Action (Action)
import Solid.Control as Control
import Solid.Store as Store
import Solid.Utility as Utility
import Solid.Start.RequestEvent (LocalKey)
import Solid.Reactivity as Reactivity
import Effect.Ref (Ref)
import Solid.Reactivity (createEffect_, createRenderEffect_, flush)
import Solid.Lifecycle (onCleanup)
import Solid.Component.JS as JS
import Solid.DOM as DOM
import Solid.DOM (TrustedHtml)
import Solid.Component as Component
import Solid.Router.Path (href)
import Solid.Signal (createSignal, createSignalWith, getCommitted, set, modify_)
import Solid.Web (isServer)
import Solid.Web as Web
import Solid.Web.SSR as SSR
import Solid.Signal as Signal
import Solid.Lifecycle as Life
import Solid.Refined as Refined
import DOM.HTML.Indexed.InputType (InputType(..))
import Solid.DOM.Aria as Aria
import Solid.DOM.HTML as H
import Solid.DOM.SVG as S
import Solid.JSX (JSX, text, empty)
import Solid.Meta as Meta
import Solid.Signal (Accessor, Async, Binding, Setter, Signal)
import Web.HTML.HTMLInputElement (HTMLInputElement)
import Web.UIEvent.KeyboardEvent (KeyboardEvent)
import Web.UIEvent.KeyboardEvent as KeyboardEvent
import Web.UIEvent.MouseEvent (MouseEvent)

newtype RowId = RowId Int
derive instance Newtype RowId _
derive instance Generic RowId _
data Filter = All | User RowId (Maybe String)
derive instance Generic Filter _
data ActionChoice = IdleChoice | PickChoice Int (Maybe String)
derive instance Generic ActionChoice _
data Hidden = Done | Waiting (Accessor Int)
derive instance Generic Hidden _
newtype Suspended = Suspended (Async Int)
derive instance Generic Suspended _
data Opaque = Opaque String
`;

const accepted = [
  ["Revision.Snapshot Refined.UserEntity { name :: String, active :: Boolean } -> Mutation.Change Refined.UserEntity { name :: String }", '\\original -> Mutation.edit original { name: "Ada" }'],
  ['App.Component (premium :: Boolean) {}', 'App.component \\_ -> do\n  locale <- Render.locale\n  premium <- Render.flag @"premium"\n  pure (H.h1 {} (if premium then locale else "free"))'],
  ['KeyedArray "id" Refined.UserId { id :: Refined.UserId, name :: String } -> Setup JSX', '\\initial -> do\n  users <- Store.collection @"id" initial\n  pure $ Control.forEachRow users \\user -> H.li {} (_.name <$> user)'],
  ["Component.Component {}", 'Component.scoped \\_ -> do\n  n <- Owned.signal 0\n  double <- Reactivity.deriveMemo ((_ * 2) <$> n.value)\n  pure $ H.button { onClick: Event.handler \\_ -> n.modify (_ + 1) } (show <$> double)'],
  ["Component.Component {}", 'Component.scoped \\_ -> do\n  n <- Owned.signal 0\n  Owned.onSettled (Scope.interval 1000 (n.modify (_ + 1)))\n  pure $ H.p {} (show <$> n.value)'],
  ["Component.Component {}", 'Component.scoped \\_ -> do\n  n <- Owned.signal 0\n  run <- Event.latest\n  pure $ H.button { onClick: Event.handler \\_ -> run (pure 1) (const (n.set 1)) } "Run"'],
  ["Server.ServerQuery Int String -> Server.ServerMutation String String -> Router.Page (id :: Int)", "\\getUser saveUser -> Router.page \\params -> do\n  user <- Query.useQuery getUser (_.id <$> params)\n  save <- Mutation.useMutation saveUser\n  pure $ Control.await empty user.data \\current -> H.button { disabled: save.pending, onClick: Event.handle current save.run } current"],
  ["Mutation.Retryable Int Int -> Setup JSX", '\\order -> do\n  save <- Mutation.useMutation order\n  pure $ Mutation.view save { idle: empty, pending: empty, succeeded: text <<< show, failed: \\_ retry -> H.button { onClick: retry } "Retry" }'],
  ["Event.Event Unit -> Component.Component {}", '\\onSave -> Component.scoped \\_ -> do\n  n <- Owned.signal 0\n  pure $ H.button { onClick: Event.handler \\_ -> n.modify (_ + 1) *> Event.lift onSave } "Save"'],
  ["Component.ComponentFor Component.Browser {}", 'Component.browserComponent \\_ -> do\n  _ <- Event.latest\n  pure empty'],
  ["JSX -> JSX", 'Control.errored (\\_ reset -> pure (H.button { onClick: Event.handler \\_ -> reset } "Retry"))'],
  ["Query.Query Int String -> Event.Event Unit", 'Query.revalidate'],
  ["Codec.Codec ActionChoice", 'Codec.derivedGeneric'],
  ["Accessor Refined.UserId -> Setup (Refined.UserId -> Accessor Boolean)", 'Store.createSelector identity'],
  ["Server.ServerMutation Int Int -> Setup JSX", '\\order -> do\n  save <- Mutation.useMutation order\n  pure $ Mutation.view save { idle: empty, pending: empty, succeeded: text <<< show, failed: const empty }'],
  ["Accessor Refined.SafeUrl -> JSX", "\\url -> H.a { href: url } \"link\""],
  ["Maybe JSX", 'DOM.customElement "x-number" { "on:number": DOM.customEvent Codec.int (const (pure unit)) } []'],
  ["Accessor Int -> Setup (Int -> Accessor Boolean)", "Store.createSelector identity"],
  ["Async Int -> Setup (Int -> Async Boolean)", "Store.createSelector identity"],
  ["Accessor Int -> Accessor String -> JSX", "\\a b -> Control.loadingOn ({ a: _, b: _ } <$> a <*> b) empty empty"],
  ["JS.JsComponent (required :: Int, optional :: Maybe String) -> JSX", "\\widget -> JS.jsElement widget { required: 4 }"],
  ["Array { id :: RowId } -> Either (DuplicateKey RowId) (KeyedArray \"id\" RowId { id :: RowId })", "Keyed.fromArray @\"id\""],
  ["Accessor (KeyedArray \"id\" RowId { id :: RowId }) -> JSX", "\\xs -> Control.forEachBy xs (\\_ -> pure empty)"],
  ["Accessor Filter -> JSX", "\\key -> Control.loadingOn key empty empty"],
  ["Codec.Codec { ids :: Array RowId }", "Codec.record { ids: Codec.array (Codec.wrapped Codec.int) }"],
  ["Request.RequestEvent -> Effect (Maybe Int)", "Request.readLocal @\"count\" (Request.registry @\"test\" { count: Codec.int })"],
  ["Async String -> JSX", "\\source -> Control.await empty source text"],
  ["TrustedHtml -> JSX", "\\safe -> H.section {} (DOM.html safe)"],
  ["Signal Int -> Action Unit", "\\(_ /\\ s) -> set s 3"],
  ["Accessor (Array (Keyed.Reference { id :: Int })) -> JSX", "\\xs -> Control.forEachByReference xs (\\_ -> pure empty)"],
  ["Accessor String -> Accessor Boolean -> JSX", `\\label disabled -> H.div { "data-id": label, role: "group", "aria-label": label, "aria-hidden": disabled, "aria-level": 2, "aria-valuenow": 0.5, "aria-checked": Aria.Mixed, "aria-live": Aria.Polite, "aria-relevant": Aria.All }
  [ H.input { ref: \\input -> pure unit, type: InputText, value: label, disabled, onKeyDown: Event.handler \\event -> void (pure (KeyboardEvent.key event)) }
  , H.label { for: "name", class: { active: disabled, static: true }, style: { color: label } } label
  , H.td { colSpan: 2, "on:custom": Event.handler \\_ -> pure unit } []
  , S.svg { viewBox: "0 0 1 1" } (S.path { d: "M0", strokeWidth: "2" } [])
  ]`],
  ["Binding String -> Binding Boolean -> JSX", `\\name done -> H.div {}
  [ H.input { bindValue: name }, H.textarea { bindValue: name } [], H.input { type: InputCheckbox, bindChecked: done } ]`],
  ["JSX", `Meta.meta { key: "image-1", name: "og:image", content: "a.png" }`],
];

// [why, type, expression, a fragment of the error]
const rejected = [
  ["render inputs outside application", "Setup String", "Render.locale", "AppSetup"],
  ["unknown flag", "App.AppSetup (premium :: Boolean) Boolean", 'Render.flag @"premuim"', "premuim"],
  ["non-boolean flag", 'App.Application "demo" "v1" (premium :: Int) {}', 'App.application @"demo" @"v1" "build" { premium: 1 } Codec.derived (App.component (const (pure empty)))', "Flags"],
  ["incompatible flag schema", "App.Component (admin :: Boolean) {} -> App.AppSetup (premium :: Boolean) JSX", "\\child -> App.element child {}", "admin"],
  ["unwrapping an application component", "App.Component () {} -> JSX", "\\child -> Component.element child {}", "Component"],
  ["coercing a flag schema", "App.AppSetup (admin :: Boolean) Int -> App.AppSetup (premium :: Boolean) Int", "coerce", "Coercible"],
  ["cached query outside router", "Server.ServerQuery Int String -> Setup Unit", "\\load -> void (Query.useQuery load (pure 1))", "Routed"],
  ["low-level query outside router", "Query.Query Int String -> Setup Unit", "\\q -> void (Query.createQuery q (pure 1))", "Routed"],
  ["navigation outside router", "Setup Router.Navigate", "Router.useNavigate", "Routed"],
  ["coercing route setup", "Router.RouteSetup Int -> Setup Int", "coerce", "Coercible"],
  ["browser width in universal setup", "Setup Int", "Browser.windowWidth", "Browser"],
  ["switching ID domains", "Refined.Id Filter -> Refined.UserId", "coerce", "Coercible"],
  ["foreign entity patch", 'Store.Collection Store.Local "id" Refined.UserId { name :: String } -> Refined.Id Filter -> Effect Unit', '\\users id -> Store.patch users id { name: "wrong" }', "UserEntity"],
  ["patching the identity", 'Store.Collection Store.Local "id" Int { id :: Int } -> Effect Unit', '\\users -> Store.patch users 1 { id: 2 }', "Lacks"],
  ["unversioned patch", 'Store.Collection Store.Versioned "id" Int { name :: String } -> Effect Unit', '\\users -> Store.patch users 1 { name: "wrong" }', "Versioned"],
  ["detached memo writer", "forall s. Reactivity.MemoWriter s Int -> Event.Event Unit", "\\writer -> Event.sendDetached (pure unit) (const (Reactivity.setMemo writer 0))", "Detached"],
  ["detached signal write", "Setter Int -> Event.Event Unit", "\\writer -> Event.sendDetached (pure unit) (const (set writer 0))", "CanWrite"],
  ["cross-owner dispatch", "forall s t. Event.EventFor s Unit -> Unit -> Event.DispatchFor t", "\\write -> Event.handler (const write)", "rigid"],
  ["cross-owner subscription", "forall s t. Event.EventFor s Unit -> Component.Owned t Unit", "\\write -> Owned.onSettled (Scope.timeout 1 write)", "rigid"],
  ["escape through settled", "forall s. Event.EventFor s Unit -> Setup Unit", "\\write -> Life.onSettled (Scope.timeout 1 write)", "Global"],
  ["cross-owner task", "forall s t. Event.TaskFor s -> Event.EventFor t Unit -> Event.EventFor s Unit", "\\task write -> Event.send task (pure unit) (const write)", "rigid"],
  ["coercing a task region", "forall s t. Event.TaskFor s -> Event.TaskFor t", "coerce", "Coercible"],
  ["writing from a query", "Effect Unit -> Server.ServerQuery Unit Unit", "\\write -> Server.serverQuery (const (liftEffect write))", "MonadEffect"],
  ["caching a mutation", "Server.ServerMutation Int Int -> Query.Query Int Int", "Query.queryServer", "QueryMode"],
  ["loading a mutation", "Server.ServerMutation Int Int -> Int -> Async.Load Int", "Server.load", "QueryMode"],
  ["coercing a mutation", "Server.ServerMutation Int Int -> Server.ServerQuery Int Int", "coerce", "Coercible"],
  ["forging an edit", "Mutation.Change Filter { name :: String }", '{ id: 7, expectedRevision: 1, change: { name: "Ada" } }', "Change"],
  ["changing an entity domain", "Revision.Snapshot Filter { name :: String } -> Mutation.Change Refined.UserEntity { name :: String }", '\\row -> Mutation.edit row { name: "Ada" }', "UserEntity"],
  ["versioned endpoint accepting identity edits", "Server.ServerMutation (Mutation.Change Filter { id :: Int }) (Either (Mutation.Conflict Filter) Int)", "Mutation.versioned (\\_ _ _ -> pure (pure 1))", "Lacks"],
  ["editing identity", "Revision.Snapshot Filter { id :: Int } -> Mutation.Change Filter { id :: Int }", "\\row -> Mutation.edit row { id: 2 }", "Lacks"],
  ["editing an absent field", "Revision.Snapshot Filter { name :: String } -> Mutation.Change Filter { admin :: Boolean }", "\\row -> Mutation.edit row { admin: true }", "admin"],
  ["inventing a revision", "Revision.Revision Filter", "42", "Revision"],
  ["coercing a revision", "Revision.Revision Filter -> Revision.Revision Refined.UserEntity", "coerce", "Coercible"],
  ["using a row revision as a collection revision", 'Revision.Revision Filter -> Store.Snapshot "id" Int {} -> Store.Patch "id" Int {}', "Store.changes", "KeyedArray"],
  ["retry before failure", "Mutation.Retryable Int Int -> Setup Mutation.Retry", "\\save -> _.retry <$> Mutation.useMutation save", "retry"],
  ["missing mutation state", "Mutation.Retryable Int Int -> Setup JSX", "\\save -> do\n  m <- Mutation.useMutation save\n  pure $ Mutation.view m { idle: empty, pending: empty, succeeded: const empty }", "failed"],
  ["retry handler for plain mutation", "Server.ServerMutation Int Int -> Setup JSX", '\\save -> do\n  m <- Mutation.useMutation save\n  pure $ Mutation.view m { idle: empty, pending: empty, succeeded: const empty, failed: \\_ retry -> H.button { onClick: retry } "Retry" }', "WriteMode"],
  ["retrying a plain write", "Server.ServerMutation Int Int -> Setup (Event.Event Unit)", "\\save -> _.retry <$> Mutation.useMutation save", "retry"],
  ["forged URL binding dictionary", "Unit", "unit\nnewtype FakeUrl = FakeUrl String\ninstance DOM.ToBinding FakeUrl Refined.SafeUrl", "Overlapping type class instances"],
  ["forged identity dictionary", "Unit", "unit\ndata FakeKey = FakeKey Int\ninstance Keyed.StableIdentity FakeKey", "Overlapping type class instances"],
  ["forged selector dictionary", "Unit", "unit\ndata FakeKey = FakeKey Int\ninstance Store.SelectorKey FakeKey", "Overlapping type class instances"],
  ["a memo in unscoped setup", "Accessor Int -> Setup (Accessor Int)", "Reactivity.createMemo", "Owned"],
  ["coercing a component memo between owners", "forall s t. Reactivity.Memo s Accessor Int -> Reactivity.Memo t Accessor Int", "coerce", "Coercible"],
  ["a component memo in an external ref", "forall s. Ref (Reactivity.Memo s Accessor Int) -> Reactivity.Memo s Accessor Int -> Scope.Sink Unit", "\\r m -> Scope.writeRef m r", "Component memos"],
  ["a captured accessor in a ref", "Ref (Maybe (Accessor Int)) -> Maybe (Accessor Int) -> Scope.Sink Unit", "\\r m -> Scope.writeRef m r", "nested Accessor"],
  ["an exported memo writer", "forall s. Accessor Int -> Component.Owned s (Accessor Int /\\ Setter Int)", "Reactivity.createWritableMemo", "Memo"],
  ["a region chosen by its caller", "forall s. Component.Owned s JSX -> Setup JSX", "\\program -> Component.region program", "Owned"],
  ["server setup in a browser component", "Component.ComponentFor Component.Browser {}", "Component.browserComponent (\\_ -> Response.httpStatus 404 $> empty)", "Server"],
  ["coercing server setup to browser setup", "SetupFor Component.Server Unit -> SetupFor Component.Browser Unit", "coerce", "Coercible"],
  ["unrestricted effects in actions", "Effect Unit -> Action Unit", "liftEffect", "MonadEffect Action"],
  ["unrestricted Aff in actions", "Aff Unit -> Action Unit", "liftAff", "MonadAff Action"],
  ["delayed feedback in apply", "Setter Int -> Scope.Managed Unit", "\\s -> Scope.timeout 0 (set s 1)", "Mounted"],
  ["ownerless send", "Async.Load Int -> Event.Event Unit", "\\job -> Event.send job (const (pure unit))", "Task"],
  ["fabricated cursor instance", "Unit", "unit\nnewtype Fake a = Fake (Effect a)\ninstance Store.StoreCursor Fake Accessor", "Store.StoreCursor"],
  ["a wrapped effect as a cursor", "Effect Int -> Accessor Int", "Store.value", "Cursor"],
  ["coercing an async cursor", "Store.AsyncStore Int -> Store.Store Int", "coerce", "Coercible"],
  ["rewriting validated keys", 'Store.KeyedSetter "id" Int { id :: Int } -> Effect Unit', '\\s -> Store.update s (Store.each (Store.atKey @"id" (Store.set 0)))', "KeyedSetter"],
  ["changing the store key field", 'Store.KeyedSetter "id" Int Int -> KeyedArray "other" Int Int -> Effect Unit', 'Store.reconcileBy', 'other'],
  ["a branch snapshot", "Accessor { id :: Int, title :: String } -> JSX", "\\v -> Control.caseOn _.id v (\\initial _ -> pure (text initial.title))", "Int"],
  ["an unchecked DOM element", "JSX", 'DOM.element "button" {} []', "DOM.element"],
  ["a fabricated custom event", "Maybe JSX", 'DOM.customElement "x-test" { "on:pick": Event.handler \\(_ :: Int) -> pure unit } []', "Int"],
  ["a raw link", "String -> JSX", '\\url -> H.a { href: url } []', "SafeUrl"],
  ["a reactive raw image", "Accessor String -> JSX", '\\url -> H.img { src: url }', "SafeUrl"],
  ["a raw SVG link", "String -> JSX", '\\url -> S.a { href: url } []', "SafeUrl"],
  ["an unchecked form action", "JSX", 'H.form { action: "bad" } []', "SafeUrl"],
  ["an unchecked iframe document", "JSX", 'H.iframe { srcDoc: "bad" } []', "srcDoc"],
  ["a binding with an explicit value", "Binding String -> JSX", "\\s -> H.input { bindValue: s, value: \"wrong\" }", "Lacks \"value\""],
  ["a binding clobbering onInput", "Binding String -> JSX", "\\s -> H.input { bindValue: s, onInput: Event.handler \\_ -> pure unit }", "Lacks \"onInput\""],
  ["two checked writers", "Binding Boolean -> JSX", "\\s -> H.input { bindChecked: s, onCheckedChange: Event.handler \\_ -> pure unit }", "Lacks \"onCheckedChange\""],
  ["a checked binding with checked", "Binding Boolean -> JSX", "\\s -> H.input { bindChecked: s, checked: true }", "Lacks \"checked\""],
  ["a binding assembled from arbitrary signals", "Signal String -> Signal String -> JSX", "\\(a /\\ _) (_ /\\ s) -> H.input { bindValue: a /\\ s }", "Binding String"],
  ["raw HTML with children", "JSX", "H.div { innerHTML: \"a\" } \"b\"", "innerHTML"],
  ["a replacement prop on a void element", "JSX", "H.input { textContent: \"a\" }", "textContent"],
  ["untrusted HTML as content", "String -> JSX", "\\s -> H.div {} (DOM.html s)", "TrustedHtml"],
  ["competing HTML and JSX children", "TrustedHtml -> JSX", "\\s -> H.p {} [ text \"x\", DOM.html s ]", "Html"],
  ["checked change on a div", "JSX", "H.div { onCheckedChange: Event.handler \\_ -> pure unit } []", "checked"],
  ["unchecked generic event extraction", "JSX", "H.div { onInput: \\e -> void (DOM.targetChecked e :: Effect Boolean) } []", "Maybe Boolean"],
  ["unstable projected row key", "Array { id :: { n :: Int } } -> Either (DuplicateKey { n :: Int }) (KeyedArray \"id\" { n :: Int } { id :: { n :: Int } })", "Keyed.fromArray @\"id\"", "Rows keyed"],
  ["immutable identity", "KeyedArray \"id\" Int { id :: Int } -> KeyedArray \"id\" Int { id :: Int }", "Keyed.update 1 { id: 2 }", "Lacks"],
  ["swapped identity", "KeyedArray \"id\" Int Int -> KeyedArray \"other\" Int Int", "coerce", "Coercible"],
  ["implicit reference", "Accessor (Array { id :: Int }) -> JSX", "\\xs -> Control.forEachByReference xs (\\_ -> pure empty)", "Reference"],
  ["unchecked rendered rows", "Accessor (Array Int) -> JSX", "\\xs -> Control.forEachBy xs (\\_ -> pure empty)", "KeyedArray"],
  ["unchecked mapped rows", "Accessor (Array Int) -> Setup (Accessor (Array Int))", "\\xs -> Utility.mapArrayBy xs (\\_ _ -> pure 0)", "KeyedArray"],
  ["unchecked reconcile rows", "Store.KeyedSetter \"id\" Int Int -> Array Int -> Effect Unit", "Store.reconcileBy", "KeyedArray"],
  ["forged checked rows", "KeyedArray \"id\" Int Int", "Keyed.KeyedArray identity []", "Unknown data constructor"],
  ["key coercion", "KeyedArray \"id\" Int Int -> KeyedArray \"id\" RowId Int", "coerce", "Coercible"],
  ["an accessor in an alternate constructor", "Accessor Hidden -> JSX", "\\key -> Control.loadingOn key empty empty", "nested Accessor"],
  ["an async inside a newtype", "Accessor Suspended -> JSX", "\\key -> Control.loadingOn key empty empty", "nested Async"],
  ["uninspectable dependency", "Accessor Opaque -> JSX", "\\key -> Control.loadingOn key empty empty", "Generic"],
  ["missing request label", "Request.RequestEvent -> Effect (Maybe String)", "Request.readLocal @\"other\" (Request.registry @\"test\" { user: Codec.string })", "other"],
  ["wrong request value", "Request.RequestEvent -> Effect Unit", "Request.writeLocal @\"user\" (Request.registry @\"test\" { user: Codec.string }) 1", "String"],
  ["namespace substitution", "Request.Registry \"a\" () -> Request.Registry \"b\" ()", "coerce", "Coercible"],
  ["a browser view on the server", "Component.View Component.Browser -> Effect Unit", "void <<< SSR.renderToString", "Browser"],
  ["a server view on the client", "Component.View Component.Server -> Effect Unit", "Web.mount", "Server"],
  ["environment coercion", "Component.View Component.Server -> JSX", "coerce", "Coercible"],
  ["component coercion", "Component.ComponentFor Component.Browser {} -> Component.Component {}", "coerce", "Coercible"],
  ["raw binding", "Accessor Int -> Setter Int -> Binding Int", "Signal.customBinding", "Unknown value"],
  ["effect in settled", "Effect Unit -> Setup Unit", "Life.onSettled", "Managed"],
  ["forged url", "String -> Refined.SafeUrl", "coerce", "Coercible"],
  ["registry coercion", "Request.Registry \"app\" (user :: Codec.Codec Int) -> Request.Registry \"app\" (user :: Codec.Codec RowId)", "coerce", "Coercible"],
  ["lossy number", "Codec.Codec Number", "Codec.derived", "FiniteNumber"],
  ["ambiguous nullable", "Codec.Codec (Nullable Unit)", "Codec.derived", "Use Maybe"],
  ["unvalidated JSON", "Codec.Codec Json", "Codec.derived", "explicit schema"],
  ["forged codec", "Codec.Codec String", "Codec.Codec { encode: identity, decode: identity }", "Unknown data constructor"],
  ["SSR codec coercion", "Async.AsyncSsr Int -> Async.AsyncSsr RowId", "coerce", "Coercible"],
  ["codec coercion", "Codec.Codec Int -> Codec.Codec RowId", "coerce", "Coercible"],
  ["mismatched codec schema", "Async.AsyncSsr { id :: String }", "Async.withCodec (Codec.record { id: Codec.int })", "String"],
  ["unpaired wire functions", "Async.AsyncSsr String", "Async.withCodec identity identity", "Codec"],
  ["a hidden dependency in awaitOn", "Accessor Hidden -> Async String -> JSX", "\\key source -> Control.awaitOn key empty source text", "nested Accessor"],
  ["unchecked indexed rows", "Accessor (Array Int) -> JSX", "\\xs -> Control.forEachByWithIndex xs (\\_ index -> pure (text (show <$> index)))", "KeyedArray"],
  ["raw effect in a load hook", "Effect Unit -> Async.Load String -> Async.Load String", "Async.onLoad", "Sink"],
  ["nested loading dependency", "Accessor (Accessor String) -> JSX", "\\key -> Control.loadingOn key empty empty", "nested Accessor"],
  ["optional nested dependency", "Accessor (Maybe (Accessor Int)) -> JSX", "\\key -> Control.loadingOn key empty empty", "nested Accessor"],
  ["nested async dependency", "Accessor { source :: Async Int } -> JSX", "\\key -> Control.loadingOn key empty empty", "nested Async"],
  ["loading dependency returning a function", "Accessor (Int -> Int) -> JSX", "\\key -> Control.loadingOn key empty empty", "computed dependency"],
  ["unchecked JavaScript callback", "JS.JsComponent (pick :: String -> Effect Unit) -> JSX", "\\widget -> JS.jsElement widget { pick: \\_ -> pure unit }", "input codec"],
  ["self migration", "Codec.Codec Int", "Codec.migrate @\"v1\" @\"v1\" Codec.int pure Codec.int", "distinct versions"],
  ["forged callback schema", "JS.Callback String -> JS.Callback Int", "coerce", "Coercible"],
  ["omitted JS component prop", "JS.JsComponent (label :: String) -> JSX", "\\widget -> JS.jsElement widget {}", "OptionalFields"],
  ["invented lazy props", "Component.Component { name :: String } -> Component.Component { fallback :: JSX, id :: Int }", "Component.lazy", "name"],
  ["reserved fallback prop", "Component.Component { fallback :: String } -> Component.Component { fallback :: JSX, fallback :: String }", "Component.lazy", "fallback"],
  ["lazy non-component export", "Component.Component { fallback :: JSX }", "Component.lazy 42", "ComponentRep"],
  ["local key coercion", "LocalKey String -> LocalKey Int", "coerce", "Coercible"],
  ["path result coercion", "Store.Path { id :: Int } Int -> Store.Path { id :: Int } String", "coerce", "Coercible"],
  ["path root coercion", "Store.Path { id :: Int } Int -> Store.Path { age :: Int } Int", "coerce", "Coercible"],
  ["an early selector read", "Async Int -> Setup (Effect Boolean)", "\\a -> Store.createSelector identity a >>= \\selected -> pure (getCommitted (selected 0))", "Async"],
  ["an unbounded async text node", "Async String -> JSX", "text", "Async String"],
  ["an unbounded async list", "Async (Array Int) -> JSX", "\\a -> Control.forEach a (\\_ -> pure empty)", "Async"],
  ["an effect writing its own input", "Signal Int -> Setup Unit", "\\(a /\\ s) -> createEffect_ a (\\_ -> modify_ s (_ + 1))", "CanWrite Sink"],
  ["an effect flushing", "Accessor Int -> Setup Unit", "\\a -> createEffect_ a (\\_ -> flush)", "Sink"],
  ["escaped owner", "Aff (Root.Owner Unit)", "Root.withRoot Root.owner", "Unit"],
  ["escaped memo", "Aff (Root.Source Unit Int)", "Root.withRoot (Root.memo (pure 1))", "Unit"],
  ["escaped writer", "Aff (Root.Writer Unit Int)", "Root.withRoot (Root.signal 1 <#> \\(_ /\\ w) -> w)", "Unit"],
  ["rebranded source", "Root.Source Int Int -> Root.Source String Int", "coerce", "Coercible"],
  ["write then sample", "Signal Int -> JSX", "\\(a /\\ s) -> H.button { onClick: Event.handler \\_ -> set s 1 *> void (getCommitted a) } []", "Event"],
  ["raw effect handler", "Effect Unit -> JSX", "\\run -> H.button { onClick: \\_ -> run } []", "Dispatch"],
  ["escaped managed listener", "Scope.Managed Unit -> Scope.Sink Unit", "identity", "Managed"],
  ["managed effect write", "Setter Int -> Scope.Managed Unit", "\\s -> set s 1", "CanWrite"],
  ["a render effect updating state", "Signal Int -> Setup Unit", "\\(a /\\ s) -> createRenderEffect_ a (set s)", "CanWrite Sink"],
  ["an owned cleanup writing state", "Setter Int -> Setup Unit", "\\s -> onCleanup (set s 1)", "CanWrite Cleanup"],
  ["a DOM ref updating state", "Setter Int -> JSX", "\\s -> H.input { ref: \\_ -> set s 1 }", "CanWrite Sink"],
  ["a delayed signal read in a loader", "Accessor Int -> Setup Unit", "\\a -> void (createAsync (pure (Async.delay (Milliseconds 1.0) *> liftEffect (getCommitted a))))", "MonadEffect Load"],
  ["lifting Aff in a loader", "Aff Int -> Setup Unit", "\\job -> void (createAsync (pure (liftAff job)))", "MonadAff Load"],
  ["lifting an effect into setup", "Setter Int -> Setup Unit", "\\s -> liftEffect (set s 1)", "MonadEffect (SetupFor"],
  ["ownedWrite escape", "Setup (Signal Int)", "createSignalWith { ownedWrite: true } 1", "ownedWrite"],
  ["an attribute the element doesn't have", "JSX", `H.div { href: "/" } []`, "href"],
  ["a value of the wrong type", "JSX", `H.button { disabled: "yes" } []`, "ToBinding String Boolean"],
  ["a string where the row has a value type", "JSX", `H.input { type: "text" }`, "ToBinding String InputType"],
  ["an accessor of the wrong type", "Accessor Int -> JSX", `\\n -> H.p { title: n } []`, "ToBinding (Accessor Int) String"],
  ["an SVG attribute of the wrong type", "JSX", `S.svg { viewBox: 1 } []`, "ToBinding Int String"],
  ["a handler for another event type", "JSX", `H.button { onClick: Event.handler \\(_ :: KeyboardEvent) -> pure unit } []`, "MouseEvent"],
  ["a ref typed as another element", "JSX", `H.div { ref: \\(_ :: HTMLInputElement) -> pure unit } []`, "HTMLDivElement"],
  ["a ref on a tag without an element", "JSX", `Meta.meta { ref: \\_ -> pure unit }`, "$element"],
  ["bindValue on an element without a value", "Binding String -> JSX", `\\s -> H.div { bindValue: s } []`, "value"],
  ["bindValue with a non-string signal", "Binding Int -> JSX", `\\s -> H.input { bindValue: s }`, "Int"],
  ["a class toggle that isn't a boolean", "JSX", `H.div { class: { active: "yes" } } []`, "ToBinding String Boolean"],
  ["a data attribute that isn't a string", "JSX", `H.div { "data-count": 1 } []`, "ToBinding Int String"],
  ["an aria attribute that doesn't exist", "JSX", `H.div { "aria-labeled": "x" } []`, "aria-labeled"],
  ["a string for an aria boolean", "JSX", `H.div { "aria-hidden": "true" } []`, "Could not match type String with type Boolean"],
  ["a string for an aria number", "JSX", `H.div { "aria-level": "2" } []`, "Could not match type String with type Int"],
  ["a string for an aria keyword", "JSX", `H.div { "aria-checked": "mixed" } []`, "Could not match type String with type Tristate"],
  ["a keyword from another attribute", "JSX", `H.div { "aria-live": Aria.Mixed } []`, "Could not match type Tristate with type Live"],
  ["a string for aria-relevant", "JSX", `H.div { "aria-relevant": "additions text" } []`, "Could not match type String with type Relevant"],
  ["an empty aria-relevant", "JSX", `H.div { "aria-relevant": [] } []`, "with type Relevant"],
  ["a combined aria-relevant", "JSX", `H.div { "aria-relevant": Aria.Additions <> Aria.Additions } []`, "Semigroup Relevant"],
  ["an on: handler for a specific event type", "JSX", `H.div { "on:ping": Event.handler \\(_ :: MouseEvent) -> pure unit } []`, "MouseEvent"],
  ["text mixed into an array of elements", "JSX", `H.div {} [ "a", H.span {} "b" ]`, "View Universal"],
  ["a signal write during setup", "Component.Component {}", `Component.component \\_ -> createSignal 0 >>= \\(_ /\\ setCount) -> set setCount 1 *> pure (text "")`, "CanWrite (SetupFor"],
  ["reading an Async with getCommitted", "Component.Component {}", `Component.component \\_ -> createAsync (pure (pure 1)) >>= \\(user /\\ _) -> getCommitted user *> pure (text "")`, "Could not match type Async with type Accessor"],
  ["a view that branches on isServer", "Component.Component {}", `Component.component \\_ -> pure (if isServer then text "server" else text "browser")`, "Could not match type Effect Boolean with type Boolean"],
  ["a route param of the wrong type", "JSX", `H.a { href: href @"/users/:id<int>" { id: "7" } } "x"`, "Could not match type Int with type String while matching label id"],
  ["duplicate route param", "Refined.SafeUrl", `href @"/:id/:id" { id: "1" }`, "Prim.Row.Cons"],
  ["empty splat route param", "Refined.SafeUrl", `href @"/*" {}`, "Route parameter name cannot be empty"],
  ["invalid optional filter order", "Refined.SafeUrl", `href @"/:id?<int>" {}`, "Could not match type \"<\" with type \"/\""],
  ["hydration-id allocation inside onServer", "Setup Unit", `Setup.onServer (Setup.shared (void Component.createUniqueId))`, "ServerDecl"],
  ["raw string redirect", "Response.Reply Unit", `Response.redirect "javascript:alert(1)"`, "SafeUrl"],
  ["pure router action onSubmit outside RouteSetup", "RouterAction.RouterAction Int Int -> Setup Unit", `\\a -> RouterAction.onSubmit a (\\_ -> pure unit)`, "Routed"],
  ["__proto__ store key", "Store.Store { \"__proto__\" :: Int } -> Store.Store Int", `Store.focusKey @"__proto__"`, "Lacks"],
  ["nested accessor in JS component prop", "JS.JsComponent (x :: Maybe (Accessor Int)) -> Accessor Int -> JSX", `\\w a -> JS.jsElement w { x: pure a }`, "top-level JS prop"],
  ["effect in JS component prop", "JS.JsComponent (x :: Effect Unit) -> JSX", `\\w -> JS.jsElement w { x: pure unit }`, "passing Effect"],
  ["effect in loadingOn dependency", "Accessor (Effect Unit) -> JSX", `\\e -> Control.loadingOn e empty empty`, "not an Effect"],
];

const moduleSource = (name, cases) =>
  `module ${name} where\n\n${imports}\n${cases.map(([type, expression], i) => `x${i} :: ${type}\nx${i} = ${expression}\n`).join("\n")}`;

const bin = (name) => join(rootDir, "node_modules", ".bin", name);
const graph = workspaceGraph();
const apps = ["examples/src", "site/src"];
expect("applications have no unsafe imports, FFI or duplicate registries", checkApplications(graph, apps, readCore), []);
const audit = JSON.parse(readFileSync("purs-solid.audit.json", "utf8"));
expect("strict package audit", checkApplications(graph, apps, readCore, undefined, audit), []);
expect("consumer project with purs-solid in .spago passes strict audit", checkApplications({
  App: { path: "app/App.purs", depends: ["Solid.Signal"] },
  "Solid.Signal": { path: ".spago/p/purs-solid-abc123/src/Solid/Signal.purs", depends: ["Solid.Internal.Scope"] },
  "Solid.Internal.Scope": { path: ".spago/p/purs-solid-abc123/src/Solid/Internal/Scope.purs", depends: [] },
}, ["app"], (name) => ({ decls: [], foreign: name.startsWith("Solid.") ? ["x"] : [] }), () => false, audit), []);
expect("hoisted IsSymbol dictionary resolves registry namespace", checkApplications({
  A: { path: "app/A.purs", depends: [] },
  B: { path: "app/B.purs", depends: [] },
}, ["app"], () => ({
  decls: [
    { bindType: "NonRec", identifier: "nsDict", expression: { argument: { value: { literalType: "ObjectLiteral", value: [["reflectSymbol", { body: { value: { literalType: "StringLiteral", value: "shared-ns" } } }]] } } } },
    { bindType: "NonRec", identifier: "reg", expression: { abstraction: { type: "Var", value: { identifier: "registry", moduleName: ["Solid", "Start", "RequestEvent"] } }, argument: { type: "Var", value: { identifier: "nsDict" } } } },
  ],
}), () => false), ["B duplicates registry shared-ns in A"]);
expect("unlisted packages cannot hide an unsafe implementation", checkApplications({
  App: { path: "app/App.purs", depends: ["ThirdParty"] },
  ThirdParty: { path: ".spago/p/helper-1.0.0/src/ThirdParty.purs", depends: ["Solid.Unsafe"] },
}, ["app"], () => ({ decls: [] }), () => false, audit), ["ThirdParty -> Solid.Unsafe"]);
const fixture = graph["Examples.StartMode.Middleware"];
expect("a second declaration of the same namespace fails even through an import alias",
  checkApplications({ A: fixture, B: fixture }, ["examples/src"], () => readCore("Examples.StartMode.Middleware")),
  ["B duplicates registry start-mode in A"]);
expect("unsafe imports and FFI are rejected in consumer projects",
  checkApplications({ Bad: { path: "app/Bad.purs", depends: ["Solid.Internal.Scope", "Solid.Unsafe"] } }, ["app"], () => ({ decls: [] }), () => true),
  ["Bad -> FFI", "Bad -> Solid.Internal.Scope", "Bad -> Solid.Unsafe"]);
expect("transitive helpers cannot hide unsafe imports, FFI, or protected instances",
  checkApplications({
    App: { path: "app/App.purs", depends: ["Helper", "Alias"] },
    Helper: { path: "shared/Helper.purs", depends: ["Solid.Internal.View", "Alias"] },
    Alias: { path: ".spago/p/alias/src/Alias.purs", depends: ["Solid.Unsafe"] },
  }, ["app"], (name) => name === "Helper" ? {
    decls: [{ type: "Var", value: { identifier: "Tracked$Dict", moduleName: ["Solid", "Internal", "Tracked"] } }],
    foreign: ["interop"],
  } : { decls: [], reExports: name === "Alias" ? { "Solid.Unsafe": ["sample"] } : {} }, () => false),
  ["Alias -> Solid.Unsafe", "Helper -> FFI", "Helper -> Solid.Internal.View", "Helper defines protected instance Solid.Internal.Tracked.Tracked"]);
expect("core does not depend on the optional unsafe package",
  Object.entries(graph).filter(([, mod]) => mod.path.startsWith("src/") && mod.depends.includes("Solid.Unsafe")).map(([name]) => name), []);

const sources = JSON.parse(execFileSync(bin("spago"), ["sources", "-p", "purs-solid", "--json"], { cwd: rootDir, encoding: "utf8", stdio: ["ignore", "pipe", "ignore"] }))
  .filter((glob) => !glob.startsWith("test/") && !glob.startsWith("unsafe/"));

const dir = mkdtempSync(join(tmpdir(), "purs-solid-types-"));
try {
  const path = join(dir, "Adapter.purs");
  const js = join(dir, "Adapter.js");
  writeFileSync(path, "module Adapter where\nforeign import get :: Int");
  writeFileSync(js, "export const get = 1;");
  const adapter = { reason: "Test read-only adapter", foreign: ["get"], sha256: adapterDigest(path) };
  const runAudit = (foreign) => checkApplications({ Adapter: { path, depends: [] } }, [dir],
    () => ({ foreign, decls: [] }), undefined, { adapters: { Adapter: adapter } });
  expect("reviewed adapter", runAudit(["get"]), []);
  expect("new foreign declarations need review", runAudit(["get", "save"]), ["Adapter -> FFI"]);
  writeFileSync(js, "export const get = 2;");
  expect("changed foreign body needs review", runAudit(["get"]), ["Adapter -> FFI", "Adapter needs adapter review"]);
  rmSync(path);
  rmSync(js);
  cpSync(join(rootDir, "output"), join(dir, "output"), { recursive: true });
  writeFileSync(join(dir, "Accepted.purs"), moduleSource("Types.Accepted", accepted));
  rejected.forEach(([, type, expression], i) => writeFileSync(join(dir, `Rejected${i}.purs`), moduleSource(`Types.Rejected${i}`, [[type, expression]])));

  let output = "";
  try {
    execFileSync(bin("purs"), ["compile", "--json-errors", ...sources, join(dir, "*.purs"), "-o", join(dir, "output")], {
      cwd: rootDir,
      encoding: "utf8",
      stdio: ["ignore", "pipe", "pipe"],
    });
  } catch (error) {
    if (!error.stdout) throw error;
    output = error.stdout;
  }

  const errors = new Map();
  for (const error of JSON.parse(output || '{"errors":[]}').errors) {
    if (!error.moduleName?.startsWith("Types.") || error.errorCode === "ErrorParsingModule")
      throw new Error(error.filename + ": " + error.message);
    errors.set(error.moduleName, error.message.replace(/\s+/g, " "));
  }

  expect("accepted cases produce code", existsSync(join(dir, "output", "Types.Accepted", "index.js")), true);
  expect("accepted cases compile", errors.get("Types.Accepted") ?? null, null);
  rejected.forEach(([why, , , fragment], i) => {
    const error = errors.get(`Types.Rejected${i}`) ?? "";
    expect(`rejects ${why}`, error.includes(fragment) ? "rejected" : error || "compiled", "rejected");
  });
} finally {
  rmSync(dir, { recursive: true, force: true });
}
report();
