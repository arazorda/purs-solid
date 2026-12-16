module Site.Comparisons
  ( Comparison
  , Rejected
  , Snippets
  , compareCard
  , comparisons
  ) where

import Prelude

import Data.Maybe (Maybe(..), maybe)
import Solid.DOM.HTML as H
import Solid.JSX (JSX, empty, text)
import Solid.Refined (urlOrHash)

type Snippets = String -> Array { kind :: String, value :: String }

type Rejected =
  { code :: String
  , error :: String
  }

type Comparison =
  { id :: String
  , title :: String
  , summary :: String
  , tsSnippet :: String
  , tsFailure :: String
  , rejected :: Array Rejected
  , safeSnippet :: Maybe String
  , safeCommand :: Maybe String
  , safeNote :: String
  }

sample :: Snippets -> String -> JSX
sample snippets name = H.pre { class: "code" } (H.code {} (map render (snippets name)))
  where
  render token
    | token.kind == "" = text token.value
    | otherwise = H.span { class: token.kind } token.value

plain :: String -> JSX
plain source = H.pre { class: "code" } (H.code {} source)

compareCard :: Snippets -> Comparison -> JSX
compareCard snippets item =
  H.article { id: item.id, class: "compare" }
    [ H.div { class: "compare-head" }
        [ H.h4 {} (H.a { href: urlOrHash ("#" <> item.id) } item.title)
        , H.p {} item.summary
        ]
    , H.div { class: "compare-panel compare-ts" }
        [ H.div { class: "compare-bar" }
            [ H.span { class: "compare-lang" } "Solid 2 + TypeScript"
            , H.span { class: "badge badge-warn" } "Compiles · fails at runtime"
            ]
        , sample snippets item.tsSnippet
        , H.p { class: "compare-note" } [ H.strong {} "Runtime failure: ", text item.tsFailure ]
        ]
    , H.div { class: "compare-panel compare-purs" }
        [ H.div { class: "compare-bar" }
            [ H.span { class: "compare-lang" } "purs-solid"
            , H.span { class: "badge badge-err" } "Rejected at compile time"
            ]
        , H.ul { class: "rejected-list" } (renderRejected <$> item.rejected)
        , H.div { class: "compare-bar compare-bar-safe" }
            [ H.span { class: "compare-lang" } "Safe purs-solid"
            , H.span { class: "badge badge-ok" }
                ( case item.safeCommand of
                    Just _ -> "Enforced in CI"
                    Nothing -> "Compiled"
                )
            ]
        , maybe empty (sample snippets) item.safeSnippet
        , maybe empty plain item.safeCommand
        , H.p { class: "compare-note" } [ H.strong {} "Why it works: ", text item.safeNote ]
        ]
    ]
  where
  renderRejected { code, error } =
    H.li {}
      [ H.code { class: "rejected-code" } code
      , H.span { class: "rejected-err" } ("→ " <> error)
      ]

comparisons :: Array Comparison
comparisons =
  [ { id: "cmp-phases"
    , title: "1. Reactive phases: setup, effects, cleanup and feedback loops"
    , summary: "TypeScript cannot tell which reactive phase a function is executing in, so signal writes inside component setup, effects or cleanup compile silently."
    , tsSnippet: "ts-phases"
    , tsFailure: "Writing in setup triggers extra work during mount, writing an effect's own dependency creates a feedback loop, and writing in cleanup mutates state during teardown. Solid 2 can only warn in dev mode."
    , rejected:
        [ { code: "liftEffect (set setCount 1)  -- in Setup"
          , error: "No type class instance was found for MonadEffect (SetupFor Universal)"
          }
        , { code: "createEffect_ count (\\_ -> modify_ setCount (_ + 1))"
          , error: "No type class instance was found for CanWrite Sink"
          }
        , { code: "onCleanup (set setCount 0)"
          , error: "No type class instance was found for CanWrite Cleanup"
          }
        , { code: "Scope.timeout 0 (set setCount 1)  -- in Managed effect apply"
          , error: "Requires Settled (Mounted); effects cannot schedule write timers"
          }
        ]
    , safeSnippet: Just "cmp-phases"
    , safeCommand: Nothing
    , safeNote: "Derive state purely with createMemo, run external side effects in Sink via observeMemo, install timers in onSettled, and write signals only in Event/Settled/Action."
    }
  , { id: "cmp-ownership"
    , title: "2. Scoped ownership, detached roots and external refs"
    , summary: "Solid memos, writers and root owners are tied to a reactive lifetime, but plain JS/TS lets handles escape their owner or be stashed in external refs."
    , tsSnippet: "ts-ownership"
    , tsFailure: "Reading or writing a memo/owner after dispose() silently returns stale values or leaks subscriptions across scopes."
    , rejected:
        [ { code: "Root.withRoot (Root.memo (pure 1))"
          , error: "Could not match rigid type variable s (handle escapes Root.withRoot)"
          }
        , { code: "Scope.writeRef ref memo"
          , error: "Component memos cannot be stashed in an external ref"
          }
        , { code: "Event.handler (const otherOwnerWrite)"
          , error: "Rigid region mismatch: EventFor s cannot run inside owner t"
          }
        ]
    , safeSnippet: Just "cmp-ownership"
    , safeCommand: Nothing
    , safeNote: "Root.withRoot and Component.scoped introduce a fresh rank-2 region s. Plain values can be read and returned, while memos, writers and subscriptions stay pinned to their owner."
    }
  , { id: "cmp-tasks"
    , title: "3. Owner-bound async event tasks and concurrency policies"
    , summary: "Async click handlers in TypeScript have no built-in owner lifetime or concurrency policy, leading to stale-response races and post-unmount writes."
    , tsSnippet: "ts-tasks"
    , tsFailure: "A slow earlier request can resolve after a newer click and overwrite newer state, or resolve after unmount and write into a disposed component."
    , rejected:
        [ { code: "Event.send job (const (pure unit))"
          , error: "Requires an owner-scoped Task from Event.latest / Event.createTask"
          }
        , { code: "Event.sendDetached (pure unit) (const (set setName \"x\"))"
          , error: "No type class instance was found for CanWrite Detached"
          }
        , { code: "Event.send taskA (pure unit) (const ownerBWrite)"
          , error: "Rigid region mismatch between task owner and event write"
          }
        ]
    , safeSnippet: Just "cmp-tasks"
    , safeCommand: Nothing
    , safeNote: "Choose Latest, Queue or Parallel once during setup. Latest cancels superseded loads and drops completions after unmount; Event.sendDetached explicitly forbids reactive writes."
    }
  , { id: "cmp-async"
    , title: "4. Async readiness, untracked reads after await and loading dependencies"
    , summary: "In Solid 2 TS, async memos suspend implicitly when read anywhere, reads after await stop tracking silently, and nested getters in loading keys go untracked."
    , tsSnippet: "ts-async"
    , tsFailure: "Reading user() outside a <Loading> boundary throws or suspends unexpectedly, and reading activeTab() after await never re-runs the memo when activeTab changes."
    , rejected:
        [ { code: "H.h1 {} user  -- where user :: Async String"
          , error: "Could not match type Async String with ready child content"
          }
        , { code: "createAsync (pure (Async.delay ms *> liftEffect (getCommitted tab)))"
          , error: "No type class instance was found for MonadEffect Load"
          }
        , { code: "Control.loadingOn nestedAccessor empty empty"
          , error: "Rejected: loading dependency contains a nested Accessor or Async"
          }
        ]
    , safeSnippet: Just "cmp-async"
    , safeCommand: Nothing
    , safeNote: "All reactive inputs are combined applicatively before Load starts (and Load excludes MonadEffect/MonadAff). Views must handle pending state via Control.await, awaitStore or loadingValue."
    }
  , { id: "cmp-router"
    , title: "5. Route-scoped hooks, typed path params and search schemas"
    , summary: "Calling router hooks outside a <Router> or mistyping a path/query string passes TypeScript and crashes or navigates to a broken URL at runtime."
    , tsSnippet: "ts-router"
    , tsFailure: "useNavigate() and useSearchParams() throw at runtime outside a router context; /user/${id()} and search.tba silently produce broken links or undefined."
    , rejected:
        [ { code: "Router.useNavigate  -- inside plain Component.component (Setup)"
          , error: "Missing Routed capability (requires Router.RouteSetup)"
          }
        , { code: "Query.useQuery getUser (pure 1)  -- inside plain Setup"
          , error: "Missing Routed capability (requires Router.RouteSetup)"
          }
        , { code: "href @\"/users/:id<int>\" { id: \"7\" }"
          , error: "Could not match type String with type Int"
          }
        ]
    , safeSnippet: Just "cmp-router"
    , safeCommand: Nothing
    , safeNote: "Router.page provides RouteSetup so hooks clean up with the route. Path patterns parse parameter types at compile time and href produces a SafeUrl directly."
    }
  , { id: "cmp-server-rw"
    , title: "6. Separating server reads from writes"
    , summary: "TypeScript treats every \"use server\" function as an arbitrary async function, so cached queries can accidentally perform writes and mutations can enter the query cache."
    , tsSnippet: "ts-server-rw"
    , tsFailure: "Prefetching, SSR hydration or cache revalidation replays getUser and mutates the database unexpectedly."
    , rejected:
        [ { code: "Server.serverQuery (\\_ -> liftEffect dbWrite)"
          , error: "No type class instance was found for MonadEffect Read"
          }
        , { code: "Query.queryServer saveUser  -- where saveUser :: ServerMutation ..."
          , error: "Could not match WriteMode with QueryMode"
          }
        , { code: "Server.load saveUser"
          , error: "Only ServerQuery (QueryMode) can be passed to Server.load"
          }
        ]
    , safeSnippet: Just "cmp-server-rw"
    , safeCommand: Nothing
    , safeNote: "ServerQuery runs in Read (read-only HTTP fetches, parallel reads, typed request locals or audited read adapters) and cannot be coerced into or replaced by a ServerMutation."
    }
  , { id: "cmp-revisions"
    , title: "7. Revision-checked entity edits and phantom IDs"
    , summary: "With plain numbers and object spreads in TypeScript, nothing stops mixing OrderId with UserId, overwriting stale revisions, or patching immutable identity fields."
    , tsSnippet: "ts-revisions"
    , tsFailure: "Passing orderId to renameUser edits the wrong record, and omitting the snapshot revision silently clobbers another user's concurrent save."
    , rejected:
        [ { code: "Mutation.edit orderSnap { name: \"Ada\" } :: Mutation.Change UserEntity ..."
          , error: "Could not match entity domain Order with UserEntity"
          }
        , { code: "Mutation.edit original { id: 2 }"
          , error: "Row lacks constraint failed: identity field \"id\" cannot be edited"
          }
        , { code: "Mutation.edit original { admin: true }"
          , error: "Field \"admin\" does not exist in snapshot row"
          }
        , { code: "42 :: Revision.Revision UserEntity"
          , error: "Could not match type Int with opaque type Revision UserEntity"
          }
        ]
    , safeSnippet: Just "cmp-revisions"
    , safeCommand: Nothing
    , safeNote: "Read.snapshot binds the entity ID, nonnegative revision and fields together. Mutation.edit checks every patched field against the snapshot and forwards ID + expected revision atomically."
    }
  , { id: "cmp-mutations"
    , title: "8. Exhaustive mutation states and attempt-scoped retries"
    , summary: "Hand-rolled mutation state in TypeScript makes it easy to forget pending/error UI, retry a non-idempotent write, or submit edited form state when clicking 'Try again'."
    , tsSnippet: "ts-mutations"
    , tsFailure: "Double-clicking submits duplicate writes, pending/success feedback is omitted, and clicking 'Try again' reads the latest form input instead of retrying the failed attempt."
    , rejected:
        [ { code: "Mutation.view m { idle, pending, succeeded }"
          , error: "Missing required branch \"failed\""
          }
        , { code: "failed: \\_ retry -> ...  -- on plain ServerMutation"
          , error: "WriteMode mismatch: only Mutation.Retryable supplies a retry handler"
          }
        , { code: "_.retry <$> Mutation.useMutation save"
          , error: "No standalone retry field; retry exists only inside the failed branch"
          }
        ]
    , safeSnippet: Just "cmp-mutations"
    , safeCommand: Nothing
    , safeNote: "Mutation.view enforces all four states. For Mutation.idempotent / idempotentVersioned endpoints, the failed branch receives a live retry handler pinned to that attempt's original input and idempotency key."
    }
  , { id: "cmp-collections"
    , title: "9. Duplicate-checked keyed arrays, collections and versioned stores"
    , summary: "Solid's <For keyed={...}> and reconcile() accept arbitrary arrays, so duplicate keys, mutated row IDs or stale server snapshots break UI identity only at runtime."
    , tsSnippet: "ts-collections"
    , tsFailure: "Duplicate IDs corrupt DOM reuse in <For> and reconcile(), mutating row.id breaks tracking, and out-of-order server snapshots silently resurrect deleted rows."
    , rejected:
        [ { code: "Control.forEachBy rawArray (\\_ -> pure empty)"
          , error: "Expected KeyedArray, not raw Array"
          }
        , { code: "Store.patch todos id { id: otherId }"
          , error: "Lacks \"id\": patches cannot mutate the collection's identity field"
          }
        , { code: "Store.patch users orderId { name: \"Ada\" }"
          , error: "Could not match type Id Order with UserId (UserEntity)"
          }
        , { code: "Store.changes rowRevision nextSnapshot"
          , error: "Row Revision cannot stand in for a CollectionRevision"
          }
        ]
    , safeSnippet: Just "cmp-collections"
    , safeCommand: Nothing
    , safeNote: "Keyed.fromArray @\"id\" validates uniqueness once up front. Store.collection keeps entity IDs nominal and forbids patching keys; Store.versionedCollection rejects stale revisions and retired IDs."
    }
  , { id: "cmp-dom"
    , title: "10. SafeUrl, TrustedHtml, non-conflicting bindings and WAI-ARIA"
    , summary: "TypeScript JSX lets untrusted strings flow into href or innerHTML, allows conflicting controlled/bound props on inputs, and accepts arbitrary strings for ARIA attributes."
    , tsSnippet: "ts-dom"
    , tsFailure: "A javascript: URL executes on click, raw HTML injects scripts while fighting with JSX children, and aria-expanded=\"yes\" breaks assistive tech silently."
    , rejected:
        [ { code: "H.a { href: rawString } \"Website\""
          , error: "Expected SafeUrl (from Router.href or Refined.safeUrl), not String"
          }
        , { code: "H.p { innerHTML: bio } \"Fallback\""
          , error: "innerHTML is forbidden; DOM.html requires TrustedHtml as the sole child"
          }
        , { code: "H.input { bindValue: input, value: \"x\" }"
          , error: "Lacks \"value\": bindValue reserves value, onInput and onValueInput"
          }
        , { code: "H.input { \"aria-expanded\": \"yes\" }"
          , error: "Could not match type String with type Boolean"
          }
        ]
    , safeSnippet: Just "cmp-dom"
    , safeCommand: Nothing
    , safeNote: "URL props require SafeUrl, rich HTML goes through Solid.Sanitize (TrustedHtml), bindValue pairs reads/writes cleanly, and aria-* attributes follow WAI-ARIA 1.2 types."
    }
  , { id: "cmp-codecs"
    , title: "11. Shared wire codecs, finite numbers and typed request registries"
    , summary: "JSON.parse(raw) as T erases all runtime validation in TypeScript, NaN/Infinity silently turn into null, and middleware event.locals keys are untyped strings."
    , tsSnippet: "ts-codecs"
    , tsFailure: "Malformed API/storage data crashes deep inside UI rendering, NaN becomes null on the wire, and event.locals.greter silently returns undefined."
    , rejected:
        [ { code: "Codec.derived :: Codec.Codec Number"
          , error: "Rejected: raw Number can encode NaN/Infinity (use Refined.FiniteNumber)"
          }
        , { code: "Codec.derived :: Codec.Codec (Nullable String)"
          , error: "Rejected: ambiguous Nullable (use Maybe for lossless optionals)"
          }
        , { code: "Request.readLocal @\"greter\" locals event"
          , error: "Registry \"docs-compare\" lacks label \"greter\""
          }
        , { code: "Request.writeLocal @\"greeter\" locals 1 event"
          , error: "Could not match type Int with type String"
          }
        ]
    , safeSnippet: Just "cmp-codecs"
    , safeCommand: Nothing
    , safeNote: "Codec.derived and Codec.derivedGeneric pair encoders/decoders with structured error paths and versioned migrations. Request.registry checks middleware/query local names and types at compile time."
    }
  , { id: "cmp-hydration"
    , title: "12. Rendering environments, hydration snapshots and typed feature flags"
    , summary: "TypeScript does not separate browser setup from SSR setup, so reading window, Date.now() or unshared flag maps during render causes server crashes or hydration mismatches."
    , tsSnippet: "ts-hydration"
    , tsFailure: "window.innerWidth throws ReferenceError on the server, Date.now() differs between SSR and client hydration, and flags[\"premuim\"] silently reads undefined."
    , rejected:
        [ { code: "Browser.windowWidth  -- inside universal Setup"
          , error: "Could not match environment Universal with Browser"
          }
        , { code: "Response.httpStatus 404  -- inside Component.browserComponent"
          , error: "Browser setup does not provide ServerResponse"
          }
        , { code: "Render.flag @\"premuim\""
          , error: "Flag schema lacks label \"premuim\""
          }
        , { code: "Render.locale  -- outside Application.component"
          , error: "Requires AppSetup (cannot read request snapshot in plain Setup)"
          }
        ]
    , safeSnippet: Just "cmp-hydration"
    , safeCommand: Nothing
    , safeNote: "Application.component captures clock, locale, time zone, seed and Boolean flags once for both SSR and hydration, validating app name, schema version and build ID before claiming DOM. Browser listeners attach in onSettled."
    }
  , { id: "cmp-unsafe"
    , title: "13. Isolated escape hatches and strict CI auditing"
    , summary: "In TypeScript, untrack(), innerHTML, as any and unreviewed third-party helpers can appear in any file without a machine-checked boundary."
    , tsSnippet: "ts-unsafe"
    , tsFailure: "One untracked read, raw innerHTML injection or unsafe cast in a feature file or dependency silently undermines the rest of the app's guarantees."
    , rejected:
        [ { code: "import Solid.Unsafe as Unsafe  -- in an unreviewed module"
          , error: "purs-solid check --strict: forbidden Solid.Unsafe import (not pinned in purs-solid.audit.json)"
          }
        , { code: "import Solid.Internal.Scope as Internal"
          , error: "purs-solid check --strict: forbidden internal module import"
          }
        , { code: "instance DOM.ToBinding FakeUrl Refined.SafeUrl"
          , error: "Overlapping protected type class instance (rejected by purs and checker)"
          }
        , { code: "Request.registry @\"start-mode\" { ... }  -- duplicate namespace"
          , error: "purs-solid check --strict: duplicate Request.Registry namespace"
          }
        ]
    , safeSnippet: Nothing
    , safeCommand: Just "spago build\npurs-solid check --strict src\n\n# Reviewed FFI / Solid.Unsafe adapters are pinned by SHA-256\n# in purs-solid.audit.json (any edit requires re-review)."
    , safeNote: "Escape hatches live outside core purs-solid in the optional purs-solid-unsafe package. Strict CI checking inspects compiled CoreFn across your app and transitive dependencies."
    }
  ]
