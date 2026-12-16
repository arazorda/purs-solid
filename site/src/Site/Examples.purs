module Site.Examples
  ( ExampleSlug(..)
  , examplePath
  , examplesIndex
  , examplePage
  ) where

import Prelude

import Examples.SolidSite.Actions as ExActions
import Examples.SolidSite.Async as ExAsync
import Examples.SolidSite.Projections as ExProjections
import Examples.SolidSite.Sierpinski as ExSierpinski
import Examples.SolidSite.Stores as ExStores
import Examples.TodoMVC as ExTodo
import Solid.Component as Component
import Solid.DOM.HTML as H
import Solid.JSX (JSX, fragment, text)
import Solid.Meta as Meta
import Solid.Refined (urlOrHash)
import Solid.Router.Path (href)

type Snippets = String -> Array { kind :: String, value :: String }

data ExampleSlug
  = ExTodo
  | ExAsync
  | ExStores
  | ExProjections
  | ExActions
  | ExSierpinski

derive instance eqExampleSlug :: Eq ExampleSlug

type SafetyDiff =
  { topic :: String
  , solidTs :: String
  , pursSolid :: String
  }

type PerfRow =
  { metric :: String
  , solid :: String
  , purs :: String
  }

type ExampleSpec =
  { slug :: ExampleSlug
  , path :: String
  , navLabel :: String
  , title :: String
  , sourceLabel :: String
  , solidUrl :: String
  , pursUrl :: String
  , tagline :: String
  , description :: String
  , stageHint :: String
  , stageClass :: String
  , safetySummary :: String
  , perfBadge :: String
  , safety :: Array SafetyDiff
  , perf :: Array PerfRow
  , snippets :: Array { label :: String, region :: String }
  , render :: JSX
  }

repoBase :: String
repoBase = "https://github.com/arazorda/purs-solid/blob/main/"

solidSiteRepl :: String
solidSiteRepl = "https://github.com/solidjs/solid-site/blob/main/src/components/repl/examples.ts"

examplePath :: ExampleSlug -> String
examplePath = case _ of
  ExTodo -> "/examples/todo"
  ExAsync -> "/examples/async"
  ExStores -> "/examples/stores"
  ExProjections -> "/examples/projections"
  ExActions -> "/examples/actions"
  ExSierpinski -> "/examples/sierpinski"

allExamples :: Array ExampleSpec
allExamples =
  [ { slug: ExTodo
    , path: "/examples/todo"
    , navLabel: "TodoMVC"
    , title: "TodoMVC (Three-Layer Async & Optimistic)"
    , sourceLabel: "solidjs/solid · examples/todos"
    , solidUrl: "https://github.com/solidjs/solid/tree/main/examples/todos"
    , pursUrl: "https://github.com/arazorda/purs-solid/tree/main/examples/src/TodoMVC"
    , tagline: "Persistent localStorage, ~33% simulated write failures, per-item retry, optimistic actions, hash routing."
    , description: "Rebuilds Solid 2.0's canonical three-layer TodoMVC: a durable localStorage backend with 400 ms latency and ~33% random failures, an ephemeral per-item error/retry overlay underneath, and optimistic action transitions on top."
    , stageHint: "Press Enter to add tasks. Saves take 400 ms and fail ~33% of the time—failed rows stay visible with a retry button (↻). Filters update the URL hash."
    , stageClass: "example-stage-todo"
    , safetySummary: "Typed TodoError ADT replaces args: any[] + as any; Codec.derived validates localStorage; KeyedArray + reconcileKeyed preserves DOM rows."
    , perfBadge: "3.9 ms toggle · 1.0 ms add (50 items)"
    , safety:
        [ { topic: "Per-item retry payload"
          , solidTs: "Stores { type, args: any[] } and invokes (actions[error.type] as any)(...error.args) — typos or mismatched argument lists compile cleanly."
          , pursSolid: "Uses a closed TodoError ADT (RetryAdd ServerTodo | RetryRemove String | RetryToggle String Boolean) with exhaustive pattern matching and zero casts."
          }
        , { topic: "Persistent storage decoding"
          , solidTs: "JSON.parse(localStorage.getItem('TODOS') || '[]') trusts arbitrary storage contents at runtime."
          , pursSolid: "Decodes and encodes via Boundary.readStorageSink / writeStorageSink with Codec.derived, rejecting malformed JSON or wrong field types."
          }
        , { topic: "Keyed row identity across refreshes"
          , solidTs: "Relies on runtime convention that every todo has a unique string id."
          , pursSolid: "Validates uniqueness through KeyedArray @\"id\" before calling Store.reconcileKeyed, preserving <li> DOM nodes across async refreshes."
          }
        , { topic: "Lifecycle & phase boundaries"
          , solidTs: "Hash listener cleanup, action writes, and async reads all share plain JS functions."
          , pursSolid: "Browser.onHashChange attaches in Owned.onSettled with automatic teardown; Action.await only suspends on Load; Store.updateOptimistic only compiles inside Action."
          }
        ]
    , perf:
        [ { metric: "Optimistic toggle (50 todos)", solid: "4.0 ms", purs: "3.9 ms" }
        , { metric: "Optimistic add (50 todos)", solid: "1.7 ms", purs: "1.0 ms" }
        , { metric: "Production bundle (gzip / brotli)", solid: "34.7 / 31.6 kB", purs: "51.2 / 46.3 kB" }
        ]
    , snippets:
        [ { label: "Typed retry ADT (no args: any[])", region: "ex-todo-types" }
        , { label: "Three-layer optimistic projection & action", region: "ex-todo-layers" }
        ]
    , render: Component.element ExTodo.todoApp {}
    }
  , { slug: ExAsync
    , path: "/examples/async"
    , navLabel: "Async"
    , title: "Async Cascading Selects"
    , sourceLabel: "solidjs.com · Async REPL"
    , solidUrl: solidSiteRepl
    , pursUrl: repoBase <> "examples/src/SolidSite/Async.purs"
    , tagline: "Dependent async memos with derived writable signals, stale-while-revalidate transitions, and zero sync effects."
    , description: "Two chained async lookups (State → City). Picking a new state disables the city dropdown via isPending while keeping the previous committed selection visible until the new city list resolves, then resets the city automatically."
    , stageHint: "Pick a city, then switch states. Watch the city select disable while loading while the selection text stays consistent until both settle together."
    , stageClass: "example-stage-default"
    , safetySummary: "Async a cannot be read outside Control.awaitMemo; derived writable memos stay region-bound in Component.scoped; no reactive reads after await."
    , perfBadge: "Exact DOM & transition parity"
    , safety:
        [ { topic: "Unread async values"
          , solidTs: "Reading states() or cities() outside a <Loading> boundary compiles cleanly and suspends or throws at runtime."
          , pursSolid: "Owned.async and Owned.asyncFrom return Memo s Async a, which cannot render directly until unwrapped through Control.awaitMemo."
          }
        , { topic: "Derived writable signals"
          , solidTs: "createSignal(() => states()[0]) returns a plain getter/setter pair that can escape its component owner."
          , pursSolid: "deriveWritableMemo ties both the derived Memo s Async and its MemoWriter s to the component's rank-2 region s."
          }
        , { topic: "Reactive reads after await"
          , solidTs: "Reading a signal after await inside an async memo silently stops tracking."
          , pursSolid: "Inputs are lifted before Load begins (getCities <$> state); Load has no MonadEffect or getCommitted."
          }
        ]
    , perf:
        [ { metric: "Parity checks vs. Solid TSX", solid: "Reference", purs: "100% match (runtime + compiled)" }
        , { metric: "Production bundle (gzip / brotli)", solid: "22.5 / 20.5 kB", purs: "35.1 / 31.8 kB" }
        ]
    , snippets: [ { label: "Compiled PureScript component", region: "ex-async" } ]
    , render: Component.element ExAsync.app {}
    }
  , { slug: ExStores
    , path: "/examples/stores"
    , navLabel: "Draft Stores"
    , title: "Draft Store Shopping Cart"
    , sourceLabel: "solidjs.com · Draft Stores REPL"
    , solidUrl: solidSiteRepl
    , pursUrl: repoBase <> "examples/src/SolidSite/Stores.purs"
    , tagline: "Fine-grained nested store updates with composed paths, memoized total, and empty fallback."
    , description: "A shopping cart backed by Solid's store proxy. Incrementing a quantity updates only that single text node without recreating the <li> row; decrementing to 0 removes the item in the same batch."
    , stageHint: "Click + or − on any item, add mugs, or decrement everything to 0 to trigger the empty fallback."
    , stageClass: "example-stage-default"
    , safetySummary: "Pure Store.Update paths checked at the field level; Store.update only compiles in Event/Action; focusKey cursors never mutate state."
    , perfBadge: "2.7 ms vs. 2.4 ms (add 50 items)"
    , safety:
        [ { topic: "Draft mutation vs. typed updates"
          , solidTs: "setCart(draft => ...) allows arbitrary mutations, missing bounds checks (draft.items[index].qty when index === -1), and writing inside Setup or effects."
          , pursSolid: "Store.Update values compose purely (Store.eachWhere <> Store.filter) against verified record labels (atKey @\"items\", atKey @\"qty\") and apply only in CanWrite phases."
          }
        , { topic: "Fine-grained cursor reads"
          , solidTs: "Destructuring item fields loses reactivity silently."
          , pursSolid: "Store.focusKey @\"qty\" row returns a typed cursor; reading through value keeps per-field tracking explicit."
          }
        ]
    , perf:
        [ { metric: "50 batched qty increments", solid: "0.2 ms", purs: "0.3 ms" }
        , { metric: "Add 50 items", solid: "2.4 ms", purs: "2.7 ms" }
        , { metric: "Production bundle (gzip / brotli)", solid: "22.1 / 20.3 kB", purs: "34.6 / 31.4 kB" }
        ]
    , snippets: [ { label: "Compiled PureScript component", region: "ex-stores" } ]
    , render: Component.element ExStores.app {}
    }
  , { slug: ExProjections
    , path: "/examples/projections"
    , navLabel: "Projections"
    , title: "1,000-Row Selection Projection"
    , sourceLabel: "solidjs.com · Projections REPL"
    , solidUrl: solidSiteRepl
    , pursUrl: repoBase <> "examples/src/SolidSite/Projections.purs"
    , tagline: "Keyed selection across 1,000 rows where each click notifies only the 2 affected rows."
    , description: "Renders 1,000 rows and counts how many rows re-ran on the last click. Selecting a new row updates only the old row and the new row (2); clicking the already-selected row updates 0."
    , stageHint: "Click any row in the scrollable 1,000-row list. Watch the counter drop from 1000 to 2 (or 0 when re-clicking the active row)."
    , stageClass: "example-stage-default"
    , safetySummary: "No impure side-effects in render accessors; Store.createSelector encapsulates the projection safely; Event.latest cancels superseded timers."
    , perfBadge: "20.2 ms mount · 2 rows notified"
    , safety:
        [ { topic: "Pure derived accessors"
          , solidTs: "Increments a mutable checks++ counter directly inside the JSX style expression isSelected(row.id)."
          , pursSolid: "Derived Accessors are pure by construction; row-update counting runs in createEffectWith { defer: true } via Sink, never inside a tracked expression."
          }
        , { topic: "Safe keyed selection"
          , solidTs: "Uses a hand-rolled Record<number, true> projection with manual previous key tracking."
          , pursSolid: "Store.createSelector handles key encoding (including __proto__ safety) and owner disposal guards automatically."
          }
        , { topic: "Timer cancellation"
          , solidTs: "setTimeout(() => setChecked(checks)) is untracked and can fire after unmount."
          , pursSolid: "Event.latest binds the delayed report to the component owner, cancelling superseded or post-unmount deliveries."
          }
        ]
    , perf:
        [ { metric: "Mount 1,000 rows", solid: "14.4 ms", purs: "20.2 ms" }
        , { metric: "Select row (1k list)", solid: "0.3 ms", purs: "1.2 ms" }
        , { metric: "Production bundle (gzip / brotli)", solid: "22.1 / 20.2 kB", purs: "32.6 / 29.6 kB" }
        ]
    , snippets: [ { label: "Compiled PureScript component", region: "ex-projections" } ]
    , render: Component.element ExProjections.app {}
    }
  , { slug: ExActions
    , path: "/examples/actions"
    , navLabel: "Optimistic Actions"
    , title: "Optimistic Actions Todo"
    , sourceLabel: "solidjs.com · Optimistic Actions REPL"
    , solidUrl: solidSiteRepl
    , pursUrl: repoBase <> "examples/src/SolidSite/Actions.purs"
    , tagline: "Instant optimistic toggles and additions with automatic rollback on failure and zero undo code."
    , description: "Uses an async optimistic store and transactional actions. Every toggle or new item renders dimmed immediately, then settles after a 1-second simulated save—or reverts cleanly with an alert when 'Fail the next save' is checked."
    , stageHint: "Tick 'Fail the next save', then toggle a todo to watch the optimistic checkmark appear dimmed and revert automatically after 1 second."
    , stageClass: "example-stage-default"
    , safetySummary: "Store.updateOptimistic only compiles inside Action; Event.flush keeps bindValue clears from entangling with in-flight transitions."
    , perfBadge: "3.4 ms optimistic click response"
    , safety:
        [ { topic: "Optimistic writes restricted to transactions"
          , solidTs: "setTodos can be called anywhere, and non-null assertions (draft.find(...)!) fail at runtime if the item is missing."
          , pursSolid: "Store.updateOptimistic requires MonadOptimistic (only Action or Router onSubmit), and Store.eachWhere handles missing IDs without crashing."
          }
        , { topic: "Controlled input binding vs. DOM casting"
          , solidTs: "Reads event.currentTarget.elements.namedItem('text') as HTMLInputElement and mutates input.value = ''."
          , pursSolid: "Uses typed createBinding + bindValue (compile-time checked against conflicting value/onInput props) and Event.flush before launching the action."
          }
        , { topic: "Owner-bound task dispatch"
          , solidTs: "Unbound Promise.catch writes setError even if the component unmounted mid-save."
          , pursSolid: "Action.dispatch runs through Event.createTask Event.Parallel, dropping late error writes automatically on unmount."
          }
        ]
    , perf:
        [ { metric: "Optimistic toggle latency", solid: "2.1 ms", purs: "3.4 ms" }
        , { metric: "Production bundle (gzip / brotli)", solid: "32.3 / 29.4 kB", purs: "46.7 / 42.4 kB" }
        ]
    , snippets: [ { label: "Compiled PureScript component", region: "ex-actions" } ]
    , render: Component.element ExActions.app {}
    }
  , { slug: ExSierpinski
    , path: "/examples/sierpinski"
    , navLabel: "Sierpinski"
    , title: "Concurrent 60fps Sierpinski Triangle"
    , sourceLabel: "solidjs/solid · examples/sierpinski"
    , solidUrl: "https://github.com/solidjs/solid/tree/main/examples/sierpinski"
    , pursUrl: repoBase <> "examples/src/SolidSite/Sierpinski.purs"
    , tagline: "60fps requestAnimationFrame animation running while 364 idle-callback async memos update 729 hoverable dots atomically."
    , description: "Solid 2.0's concurrent rendering stress test: 364 intermediate Triangle components each schedule a 0.8 ms idle-callback async memo (~291 ms total CPU work per tick) while the container scales smoothly at 60fps and all 729 dots stay hover-responsive."
    , stageHint: "Hover over any dot while the triangle scales and counts 1 → 10. All 729 dots flip atomically on each tick without dropping frames."
    , stageClass: "example-stage-sierpinski"
    , safetySummary: "Control.loadingScope passes an opaque Boundary token so 729 leaves share one <Loading>; Browser.onAnimationFrame & Browser.idle cancel automatically."
    , perfBadge: "60.2 fps · 16.8 ms max frame · 0.2 ms hover"
    , safety:
        [ { topic: "Shared ancestor Loading boundary"
          , solidTs: "Leaf <Dot> components read async props.children implicitly and assume some ancestor rendered <Loading>."
          , pursSolid: "Control.loadingScope produces an opaque Control.Boundary token; Control.suspend requires that token at compile time so 729 leaves share one proven <Loading> boundary."
          }
        , { topic: "Frame & idle callback teardown"
          , solidTs: "Manually wires clearInterval, cancelAnimationFrame, and cancelIdleCallback inside onCleanup."
          , pursSolid: "Browser.onAnimationFrame, Scope.interval, and Browser.idle register cleanup automatically—navigating away from this page tears down all 364 fibers and rAF immediately."
          }
        ]
    , perf:
        [ { metric: "Initial settle (729 dots ready)", solid: "815.4 ms", purs: "822.9 ms (+0.9%)" }
        , { metric: "Sustained animation FPS", solid: "60.26 fps", purs: "60.16 fps" }
        , { metric: "Frame time p50 / p95 / max", solid: "16.7 / 16.7 / 16.8 ms", purs: "16.7 / 16.8 / 16.8 ms" }
        , { metric: "Dot hover latency (p50)", solid: "0.2 ms", purs: "0.2 ms" }
        , { metric: "Production bundle (gzip / brotli)", solid: "14.3 / 13.1 kB", purs: "27.0 / 24.5 kB" }
        ]
    , snippets: [ { label: "Recursive async Triangle & shared Boundary", region: "ex-sierpinski" } ]
    , render: Component.element ExSierpinski.app {}
    }
  ]

specFor :: ExampleSlug -> ExampleSpec
specFor slug = case slug of
  ExTodo -> unsafeAt 0
  ExAsync -> unsafeAt 1
  ExStores -> unsafeAt 2
  ExProjections -> unsafeAt 3
  ExActions -> unsafeAt 4
  ExSierpinski -> unsafeAt 5
  where
  unsafeAt i = case i of
    0 -> headOrFallback (allExamples)
    _ -> findOrFallback slug allExamples

  headOrFallback = case _ of
    [ a, _, _, _, _, _ ] -> a
    _ -> fallbackSpec

  findOrFallback target = case _ of
    [ a, b, c, d, e, f ]
      | a.slug == target -> a
      | b.slug == target -> b
      | c.slug == target -> c
      | d.slug == target -> d
      | e.slug == target -> e
      | otherwise -> f
    _ -> fallbackSpec

  fallbackSpec =
    { slug: ExTodo
    , path: "/examples/todo"
    , navLabel: "TodoMVC"
    , title: "TodoMVC"
    , sourceLabel: ""
    , solidUrl: solidSiteRepl
    , pursUrl: repoBase
    , tagline: ""
    , description: ""
    , stageHint: ""
    , stageClass: "example-stage-default"
    , safetySummary: ""
    , perfBadge: ""
    , safety: []
    , perf: []
    , snippets: []
    , render: Component.element ExTodo.todoApp {}
    }

sample :: Snippets -> String -> JSX
sample snippets name = H.pre { class: "code" } (H.code {} (map render (snippets name)))
  where
  render token
    | token.kind == "" = text token.value
    | otherwise = H.span { class: token.kind } token.value

examplesIndex :: Snippets -> JSX
examplesIndex _ = fragment
  [ Meta.title "Examples · purs-solid"
  , Meta.meta { name: "description", content: "Solid 2.0's official examples rebuilt in PureScript with purs-solid, tested for DOM parity and audited under strict compile-time safety." }
  , H.main { class: "examples-page" }
      [ H.section { class: "examples-hero" }
          [ H.p { class: "eyebrow" } "Solid 2.0 examples · rebuilt in PureScript"
          , H.h1 {} "Live examples, tested head-to-head against Solid 2."
          , H.p { class: "lead" }
              "Every example below is a faithful rebuild of an official Solid 2.0 demo from solidjs.com or solidjs/solid. Each runs live in your browser, passes 141 Playwright DOM and interaction parity checks against Solid's verbatim TSX across both runtime and compiled views, and clears purs-solid check --strict with zero FFI and zero Solid.Unsafe."
          , H.div { class: "actions" }
              [ H.a { class: "button primary", href: href @"/examples/todo" {} } "Try TodoMVC live"
              , H.a { class: "button", href: href @"/examples/sierpinski" {} } "Try 60fps Sierpinski"
              , H.a { class: "button", href: urlOrHash "/docs#solid-differences" } "13 compiler guarantees"
              ]
          ]
      , H.section { class: "examples-grid-section" }
          [ H.div { class: "examples-grid" } (map exampleCard allExamples) ]
      , H.section { class: "examples-summary" }
          [ H.h2 {} "Parity & performance at a glance"
          , H.p {}
              "Measured in headless Chromium from minified production builds (purs-backend-es + Vite compiled views). Fixed PureScript + Aff overhead is ~10–16 kB gzip; runtime hot paths track native Solid 2 JSX closely."
          , H.div { class: "table-wrap" }
              ( H.table {}
                  [ H.thead {}
                      ( H.tr {}
                          [ H.th {} "Example"
                          , H.th {} "Headline metric"
                          , H.th {} "Solid TSX"
                          , H.th {} "purs-solid (compiled)"
                          , H.th {} "Bundle (gzip)"
                          ]
                      )
                  , H.tbody {}
                      [ summaryRow ExTodo "TodoMVC" "Optimistic toggle / add (50 items)" "4.0 ms / 1.7 ms" "3.9 ms / 1.0 ms" "51.2 kB vs. 34.7 kB"
                      , summaryRow ExSierpinski "Sierpinski" "Sustained FPS / hover (729 dots)" "60.3 fps / 0.2 ms" "60.2 fps / 0.2 ms" "27.0 kB vs. 14.3 kB"
                      , summaryRow ExStores "Draft Stores" "Add 50 cart items" "2.4 ms" "2.7 ms" "34.6 kB vs. 22.1 kB"
                      , summaryRow ExProjections "Projections" "Mount 1k rows (2 notified/click)" "14.4 ms" "20.2 ms" "32.6 kB vs. 22.1 kB"
                      , summaryRow ExActions "Optimistic Actions" "Optimistic toggle latency" "2.1 ms" "3.4 ms" "46.7 kB vs. 32.3 kB"
                      , summaryRow ExAsync "Async" "Cascading transition parity" "Reference" "100% DOM parity" "35.1 kB vs. 22.5 kB"
                      ]
                  ]
              )
          ]
      ]
  ]
  where
  summaryRow slug name metric solidVal pursVal bundle =
    H.tr {}
      [ H.td {} (H.a { href: urlOrHash (examplePath slug) } name)
      , H.td {} metric
      , H.td {} solidVal
      , H.td {} pursVal
      , H.td {} bundle
      ]

  exampleCard item =
    H.article { class: "card example-card" }
      [ H.div { class: "example-card-meta" }
          [ H.span { class: "badge badge-ok" } "Strict safe · 0 FFI"
          , H.span { class: "example-source" } item.sourceLabel
          ]
      , H.h2 {} (H.a { href: urlOrHash item.path } item.title)
      , H.p {} item.tagline
      , H.p { class: "example-safety-line" }
          [ H.strong {} "Safer by design: ", text item.safetySummary ]
      , H.div { class: "example-card-foot" }
          [ H.span { class: "example-perf-pill" } item.perfBadge
          , H.div { class: "example-card-links" }
              [ H.a { class: "button primary button-sm", href: urlOrHash item.path } "Open live →"
              , H.a { class: "example-ext-link", href: urlOrHash item.solidUrl } "Solid TSX"
              ]
          ]
      ]

examplePage :: Snippets -> ExampleSlug -> JSX
examplePage snippets slug =
  let
    item = specFor slug
  in
    fragment
      [ Meta.title (item.title <> " · Examples · purs-solid")
      , Meta.meta { name: "description", content: item.description }
      , H.main { class: "examples-page example-detail" }
          [ H.nav { class: "example-switcher", "aria-label": "Examples" }
              ( [ H.a { class: "switcher-back", href: href @"/examples" {} } "← All examples" ]
                  <> map (switcherPill slug) allExamples
              )
          , H.header { class: "example-header" }
              [ H.div { class: "example-card-meta" }
                  [ H.span { class: "badge badge-ok" } "Passed parity vs. Solid TSX"
                  , H.span { class: "example-source" } item.sourceLabel
                  ]
              , H.h1 {} item.title
              , H.p { class: "lead" } item.description
              , H.div { class: "example-source-links" }
                  [ H.a { class: "button button-sm", href: urlOrHash item.pursUrl } "PureScript source"
                  , H.a { class: "button button-sm", href: urlOrHash item.solidUrl } "Original Solid 2 TSX"
                  ]
              ]
          , H.section { class: "example-live-section" }
              [ H.div { class: "example-live-head" }
                  [ H.h2 {} "Live app"
                  , H.p { class: "caption" } item.stageHint
                  ]
              , H.div { class: "example-stage " <> item.stageClass, id: "example-live" }
                  item.render
              ]
          , H.section { class: "example-safety-section" }
              [ H.h2 {} "How purs-solid differs — and why it's safer"
              , H.div { class: "safety-cards" } (map safetyCard item.safety)
              ]
          , H.section { class: "example-perf-section" }
              [ H.h2 {} "Measured against Solid 2 TSX"
              , H.div { class: "table-wrap" }
                  ( H.table {}
                      [ H.thead {} (H.tr {} [ H.th {} "Metric", H.th {} "Solid 2 TSX", H.th {} "purs-solid (compiled)" ])
                      , H.tbody {} (map perfRow item.perf)
                      ]
                  )
              ]
          , H.section { class: "example-code-section" }
              ( [ H.h2 {} "Compiled PureScript source" ]
                  <> map (\s -> fragment [ H.h3 { class: "code-label" } s.label, sample snippets s.region ]) item.snippets
              )
          ]
      ]
  where
  switcherPill active item =
    H.a
      { class: { "switcher-pill": true, active: item.slug == active }
      , href: urlOrHash item.path
      }
      item.navLabel

  safetyCard diff =
    H.article { class: "safety-card" }
      [ H.h3 {} diff.topic
      , H.div { class: "safety-cols" }
          [ H.div { class: "safety-col safety-col-ts" }
              [ H.span { class: "badge badge-warn" } "Solid 2 + TypeScript"
              , H.p {} diff.solidTs
              ]
          , H.div { class: "safety-col safety-col-purs" }
              [ H.span { class: "badge badge-ok" } "purs-solid"
              , H.p {} diff.pursSolid
              ]
          ]
      ]

  perfRow row =
    H.tr {}
      [ H.td {} row.metric
      , H.td {} row.solid
      , H.td {} row.purs
      ]
