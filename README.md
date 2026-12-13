# elm-agentic-starter

An Elm application substrate built for **autonomous, agentic development**. The
design question it answers is not "what is idiomatic Elm" but:

> Which arrangement has the fewest correctness guarantees that depend on an agent
> behaving, and the most that are machine-checked?

## Start here

| If you are… | Read |
| --- | --- |
| new to the repo | this file, then `GLOSSARY.md`, then `CONVENTIONS.md` |
| about to change code | `CONVENTIONS.md` — the rule you might break, and its box |
| asking "is this actually guaranteed?" | `docs/GUARANTEES.md` — the evidence per box |
| wondering why something is shaped this way | `docs/adr/` — one file per decision |
| adding a page | `docs/ADDING_A_PAGE.md` |
| debugging a failing gate | `docs/GATE.md` — one section per check |
| touching the gate or a rule | `docs/GATE.md`, then `.claude/skills/delete-comment` for the comment ban |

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

review/
  src/Factory/           the architecture rules + shared helpers
  src/ReviewConfig.elm   config + requiredRuleIds
  rendered-types.json    declared render types + every dependency's triage
  rule-registry.json     every rule, its canaries, and any recorded limit

tests/                   40 tests: domain, update, view, contract, and the
                         shell's uninhabited Msg. `avh4/elm-program-test` is a
                         test dependency so a new flow is cheap to prove.

canary/                  deliberately-bad files; the gate requires them to fail
scripts/                 verify.sh (the gate), check.sh (the change-scoped half),
                         self-test.sh (44 documented evasions), and the checks it
                         calls: lint-ratchet, doc-integrity, adr-hygiene,
                         lint-opt-outs, budget, check-recipe, strip-comments,
                         install-hooks, lint-config-guard

index.js                 the framework's client entry point. The one JS file
                         this repo keeps, because elm-pages imports `/index`.
```

Styling is `elm-tailwind-classes` over a single `app/style.css`. That file holds
only what Elm cannot express — `@theme` tokens, `body` typography, and (when a
typeface is added) `@font-face` metric overrides — and check 11 allows it by
literal path. Every colour, font, and radius name is declared there once and
reached through the generated `Theme` module, so a misspelling does not compile.

There is no `script/` codegen project and no `custom-backend-task.*`. Each was
starter scaffolding whose only effect was to contradict a rule this repo claims
to enforce — the codegen emitted `Attr.style "color" "red"` and did not compile.
Deleting them is a smaller tree with no claims lost.

## What this is not

See `CONVENTIONS.md` §"What is deliberately not here" for the omissions and why
each was chosen over the alternative.
