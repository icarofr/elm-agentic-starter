# AGENTS.md

This file is a **router**. It tells you which document to read for the decision
in front of you. It deliberately does not restate them: a copy of a doc drifts
from the doc, and the copy is the one an agent finds first.

## Read this before editing

**A failing gate means the code is wrong, not the gate.** `npm run verify` is the
only command that answers "is this right?", and `docs/GATE.md` explains what each
check prevents. Weakening a check to get a build green is the failure this repo
exists to prevent; `scripts/lint-config-guard.janet` makes it a reviewed act
requiring a `Lint-approved-by:` trailer.

## Where to look

| Decision | Read |
| --- | --- |
| Which rule am I about to break, and does it bite? | `CONVENTIONS.md` — every rule, with its box |
| Am I using this repo's words correctly? | `GLOSSARY.md` — the terms that mean something specific here |
| Is this claim actually guaranteed? | `docs/GUARANTEES.md` — the evidence per box |
| Why is the code shaped like this? | `docs/adr/README.md` — the index of decisions |
| I am adding a page | `docs/ADDING_A_PAGE.md` — five files, one order |
| The gate failed | `docs/GATE.md` — one section per check, with the failure it prevents |
| I want to write a comment | Don't. `docs/adr/0014-comments-are-adrs.md`; use `.claude/skills/delete-comment` |
| I am adding or changing a rule | `docs/GATE.md`, `docs/adr/0013-resolve-dont-match-text.md` |
| I am adding a dependency | `review/rendered-types.json`, triaged either way, or check 5 fails |
| I need a design value | `src/Design/Tokens.elm` — the only module that chooses styling |
| Is this repo as strong as the reference it is measured against? | `docs/COMPARISON.md` — one row per dimension, evidence per row |
| Should we adopt some agent-language / TS tooling instead? | `docs/AGENT-STACKS.md` — the verdict, with what was taken and refused |
| What does choosing Elm cost us? | `docs/WHY-NOT-ELM.md` — the edges where this stack loses |
| Why are the docs shaped this way? | `docs/RETRO.md` — what agents actually spent tokens on |
| I want to turn a rule on, or silencing one | `docs/adr/0015-zero-findings-over-a-ratchet.md`, `docs/lint-opt-outs.md` |
| My change should not take 20s to check | `npm run check` — change-scoped (ADR 0016); `npm run verify` is the whole tree |

## The non-Elm files

`index.js` is the framework's client entry point: `elm-pages`' bundle does
`import userInit from "/index"`, so deleting it fails the build (check 7 catches
this — it did). It returns `null` flags because `Shared.Data` is `()`. Keep it
boring: no logging, no invented flag payload, no side effects that are not
load-bearing.

`elm-pages.config.mjs` is the Vite and adapter config. Two plugins, and the
order is load-bearing: `elmTailwind()` writes the safelist and generates the typed
API, then `tailwindcss()` compiles it. Reversed, production ships unstyled
elements while dev looks fine. Its `headTagsTemplate` returns **no stylesheet**:
`app/style.css` is imported from `index.js` so Vite fingerprints it, and check 11
fails if a stylesheet `<link>` appears or a second `.css` file exists.

Styling is `elm-tailwind-classes`. `Design.Tokens` is the only module that
chooses a class; pages compose it. Three ways a class fails silently, each with a
check: written in a form the extractor cannot read (`Factory.ClassesAreLiteral`),
a literal that names no utility (check 11b, which parses the built CSS), or a
`raw` outside `Design.Tokens` (`Factory.NoRawLiteralEscape`, which also rejects a
literal spelled twice). A class list cannot be spliced — `classes (a ++ b)`
extracts nothing — so reuse is a function taking children.

The hatch is `Tw.raw`, and reaching it is a `Design.Tokens` edit, never a page
edit. The rule resolves the callee through the import table, so `raw` imported
with `exposing` and `T.raw` behind an alias are the same call; the regex version of
this check shipped green on both (ADR 0026).

`Factory.NoComment` does not reach the JS files — that rule inspects Elm — so a
comment here is unchecked prose. Prefer an ADR.

## Adding a page

The full worked example is `docs/ADDING_A_PAGE.md`. It is the exact edit this
repo's own fourth page was added with, and gate check 12 verifies its claims
against the tree, so it cannot quietly go stale.

## Anti-patterns

Each is a shape that compiles in plain Elm, which is why a rule rejects it. The
rule that rejects it is named; `CONVENTIONS.md` has the box and the rationale.

```elm
type Msg = HomeMsg Home.Msg                              -- Factory.NoChildMessage
update : Msg -> Model -> ( Model, Effect Msg )            -- Factory.NoEffectInSlices
type alias Model = { data : Maybe X, isLoading : Bool }   -- D4: use RemoteData
Html.div [ Attr.style "margin-top" "13px" ] []            -- Factory.NoRawStyle
view m = let _ = fetch m in Html.div [] []                -- Factory.NoRenderEffect
```
