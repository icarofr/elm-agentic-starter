# elm-agentic-starter

An Elm application substrate built for **autonomous, agentic development**. The
design question it answers is not "what is idiomatic Elm" but:

> Which arrangement has the fewest correctness guarantees that depend on an agent
> behaving, and the most that are machine-checked?

Elm is the substrate because the compiler is a theorem prover that runs on every
save: no `any`, no runtime type errors, no unhandled `null`, and an exhaustiveness
check that makes a forgotten `case` branch a build failure rather than a page
crash. Everything below is what it takes to make the *rest* of a codebase hold
that same standard — tests, styling, routing, and the gate itself.

## Start here

| If you are… | Read |
| --- | --- |
| new to the repo | this file, then `GLOSSARY.md`, then `CONVENTIONS.md` |
| about to change code | `CONVENTIONS.md` — the rule you might break, and its box |
| asking "is this actually guaranteed?" | `docs/GUARANTEES.md` — the evidence per box |
| wondering why something is shaped this way | `docs/adr/` — one file per decision |
| adding a page | `docs/ADDING_A_PAGE.md` |
| debugging a failing gate | `docs/GATE.md` — one section per check |
| touching the gate or a rule | `docs/GATE.md`, then ADR 0013 and ADR 0026 — the comment ban, and "resolve names, never match text" |

## The three boxes, in one paragraph

Every claim in this repo names what enforces it. **Box 3** holds for every Elm
program — the compiler rejects the alternative. **Box 2** is a check in this
repo, and the check is itself checked: it fires on a canary, and removing the
rule silences that canary specifically. **Box 1** is prose. A guarantee without a
box is a guarantee you are trusting. The full evidence table is
`docs/GUARANTEES.md`; the per-rule version is `CONVENTIONS.md`.

## Run it

```bash
npm run hooks      # once per clone: install the pre-commit hook
npm run check      # the change-scoped half: what the hook runs, ~1s
npm run verify     # the whole tree. The only command that answers "is this right?"
npm run review     # lint only
npm test           # elm-test
npm run build      # elm-pages build (SSR). NOT the gate — exits 0 on findings.
npm start          # dev server
```

`docs/GATE.md` lists every check and the failure each one prevents. `npm run
check` and `npm run verify` share their implementations rather than duplicating
them (ADR 0016), so a check cannot exist in one and not the other.

## Layout

```
src/
  Model.elm              one flat Model, one flat Msg
  Update.elm             the only dispatcher
  Requests.elm           every Cmd lives here; the only module that names Http
  Catalog.elm            the stand-in data source (pure; shared by API,
                         pre-render, and tests)
  Page/                  one update slice per page: Home, Account, OrderDetail
  Domain/                Email, Money, Order — opaque, own their decoders
  Shared/RemoteData.elm  NotAsked | Loading | Failure | Success
  Design/Tokens.elm      the only module that chooses styling values

app/                     the elm-pages boundary. Routes alias the app Model/Msg.
  Route/Index.elm        route = boundary, no state of its own
  Route/Order/Id_.elm    detail route off an :id param
  Shared.elm             layout shell; Model = (), Msg = Never
  ErrorPage.elm          uninhabited Msg
  Effect.elm             the framework's Effect, confined to app/
  Site.elm               canonical URL and site metadata
  View.elm               the framework's View record
  Api.elm                GET /api/orders, written as a real JSON file
  style.css              the one stylesheet (see Styling)

review/
  src/Factory/           the architecture rules + shared helpers
  src/ReviewConfig.elm   config + requiredRuleIds
  rendered-types.json    declared render types + every dependency's triage
  rule-registry.json     every rule, its canaries, and any recorded limit

tests/                   62 tests: domain, update, view, contract, sequence, and
                         the shell's uninhabited Msg. `avh4/elm-program-test` is
                         a test dependency so a new flow is cheap to prove.

canary/                  deliberately-bad files; the gate requires them to fail
scripts/                 verify.janet (the gate), check.janet (the change-scoped
                         half), self-test.janet (53 rows), and the checks it calls:
                         lint-ratchet, doc-integrity, adr-hygiene, lint-opt-outs,
                         budget, check-recipe, check-css, check-css-exact,
                         check-classes-rendered, strip-comments, install-hooks,
                         lint-config-guard

index.js                 the framework's client entry point. The one JS file
                         this repo keeps, because elm-pages imports `/index`.
```

## Styling

Styling is **`elm-tailwind-classes` over Tailwind v4**, with a single handwritten
stylesheet. There are no `.elm-css` values, no `Html.Attributes.style`, and no
second CSS file; all three are rules, not conventions.

```elm
import Tailwind as Tw
import Tailwind.Theme as Theme

Tw.classes [ Tw.flex, Tw.items_center, Tw.gap Theme.s4, Tw.text_simple Theme.ink ]
```

`Theme.ink` is generated from `@theme` in `app/style.css`, so a misspelled colour
does not compile. The same is true of spacing, radii, and breakpoints: they are
types, not strings.

**One stylesheet, `app/style.css`.** It holds only what Elm cannot express —
`@theme` tokens, `body` typography, and (when a typeface is added) `@font-face`
metric overrides. It is allowed by literal path in check 11, and it is the *only*
place a stylesheet `<link>` could come from; check 11 rejects injecting one.

**`@import "tailwindcss" source(none);` is load-bearing.** Without `source(none)`,
Tailwind's filesystem scan reads the 14,700-line generated `Tailwind.elm` catalog
and compiles every class it mentions. Measured: **175 KB and 2,058 rules to style
the 30 classes the app rendered then**, with "every rendered class is defined"
green throughout. After: **8.9 KB and 132 rule blocks** for the 55 classes it
renders now, 2.6 KB gzipped.

### Layout primitives

`Design.Tokens` exports typed primitives rather than raw class strings:

```elm
Tokens.stack Tokens.SpaceS4 [ Tokens.h1 "Orders", Tokens.p "…" ]
Tokens.cluster Tokens.AlignCenter [ button, link ]
Tokens.columns Tokens.TwoColumns rows
```

The primitives take **closed types** (`Space`, `Align`, `ColumnCount`,
`Measure`), not `Theme.Spacing`. This is a measured constraint, not a taste: the
generator resolves classes from AST *literals*, so `Tw.gap spacing` with a
parameter extracts nothing. A `stack` taking `Theme.Spacing` compiled fine and
rendered `gap-4` for `S5` — Tailwind silently never generated `.gap-5`. The `case`
lives inside the class list, so every branch is a literal the extractor can see.

### How a class is checked, twice

| Layer | Question | Enforcement |
| --- | --- | --- |
| source | Is every class a literal the generator can resolve? | `Factory.ClassesAreLiteral` — a rule that walks the AST |
| output | Does every class the built HTML renders have an **exact** rule in the built CSS? | check 11b, parsed by unescaped selector |
| size | Is the emitted stylesheet **exactly** the safelist, in both directions? | check 11d — set equality plus a byte ceiling |
| hatch | Is the one raw class confined, budgeted, and spelled once? | `Factory.NoRawLiteralEscape` |

The two halves of the last row do not subsume each other: a location check passes
a module repeating one literal six times; a repetition check passes a page writing
one raw class inline.

### The escape hatch

`Tw.raw` exists because the generated API is incomplete — container widths and
arbitrary properties have no typed constructor. It is confined to
`src/Design/Tokens.elm`, capped at two calls, with each literal spelled exactly
once anywhere in the tree. Exceeding it is a deliberate edit to
`Factory.NoRawLiteralEscape`, not a page-level decision.

That check is a **rule**, not a script, and that is a correction worth knowing: it
was two Python regexes, and both were defeated by `import Tailwind exposing (raw)`
or `import Tailwind as T`. A name lookup table resolves every spelling the
compiler sees. See ADR 0026.

## Why not elm-ui?

`mdgriffith/elm-ui` was the starting point and was removed after measuring it. Its
emitted stylesheet contains **no `@media` queries**: responsive behaviour comes
from `Browser.Events.onResize` feeding a JS-computed width into the view. For a
statically pre-rendered build that means the HTML is painted at one size, then
re-laid out once JS boots — a layout shift on every load, and nothing for a
crawler or a no-JS client to read.

Tailwind's breakpoints are CSS media queries, so the first paint is already the
right layout. The `elm-ui` *ergonomics* were kept as the typed primitives above.

## Tests that are shaped like the app

`avh4/elm-program-test` drives flows through the real `init`/`update`/`view`
rather than a DOM. The model assertions are exact values, not snapshots, so a
regression names the field that moved. `SequenceTest.elm` proves multi-step flows;
`ContractTest.elm` decodes the real `/api/orders` payload with the client's own
decoder, so a wire-format change fails a test instead of a page.

## What this is not

See `CONVENTIONS.md` §"What is deliberately not here" for the omissions and why
each was chosen over the alternative — including the `script/` codegen project and
the `custom-backend-task`, which were deleted because they contradicted a rule
this repo claims to enforce: the codegen emitted `Attr.style "color" "red"` and did
not compile.
