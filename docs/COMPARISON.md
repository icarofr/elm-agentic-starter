# Compared with cookout

`mattpocock/cookout` is the TypeScript reference for this repo's discipline. This
page says, dimension by dimension, where this skeleton meets it, where it beats
it, and where it is honestly weaker. A row with no evidence is a Box 1 row: trust
it only as prose.

Reference point: cookout `main` @ `02cabd17` (2026-12-11), clean, 0 behind
`origin/main`. Re-verified after the 2026-12-11 ratchet/budget repair; the
previous reference was `36f2f6ca`.

## Breadth: how much is checked

| Dimension | cookout | this repo | Verdict |
| --- | --- | --- | --- |
| Zero-finding lint gate | lint with a per-rule baseline (the codebase cannot reach zero) | `elm-review`, **zero** findings over `src/` and `app/`, check 1 | **ahead**: zero is strictly stronger than any baseline (ADR 0015) |
| Per-rule ratchet | `lint-ratchet.ts` + `lint-baseline.json`, keyed `<file> <rule>` | `scripts/lint-ratchet.janet` + `review/lint-baseline.json`, same key shape, check 16 | **matched**, after repair — see below |
| Change-scoped local check | `check.ts` + `check-plan.ts`: selects *which* unit tests by dependency graph, which browser shard reaches, refuses on red CI | `scripts/check.janet`: three path buckets (Elm app, docs, unknown→both), `RESULT:` line, fails closed (ADR 0016) | **behind in selection, ahead in honesty**: cookout's graph selection has no analogue here because there is one test suite, not shards; this runs the whole relevant suite and cannot under-select |
| Pre-commit hook | `lefthook.yml`, six jobs: partial-staging refusal, lint, format, ADR append-only, `tsc --noEmit`, depcruise seams | `scripts/hooks/pre-commit`, plain `sh`, runs the change-scoped check (ADR 0018) | **behind in breadth**: the hook here blocks a bad commit but does not type-check or check dependency seams, because `elm make` in check 7 and the rules in check 1 already cover the first and the second has no analogue yet |
| Stage budgets | `budgets.ts`, median of last 10, never fails | `scripts/budget.janet`, median of last 10, always exits 0, both stages record themselves (ADR 0017 addendum) | **matched**, after repair |
| ADR hygiene | `adr-numbers.ts` refuses number *reuse* against `origin/v1`; gaps are permitted and there are **110** of them | `scripts/adr-hygiene.janet` refuses reuse, gaps (not gapless: 0001–0019 contiguous) **and** edits to past ADRs, plus one index row each | **ahead**: three more enforced properties, verified by renumbering 0019 to 0020 and watching it fail |
| Lint opt-outs doc | `docs/lint-opt-outs.md`, config guard | `docs/lint-opt-outs.md`, `scripts/lint-opt-outs.janet`, both directions, check 18 | **matched** |
| Coding standards | `docs/coding-standards.md`, 32 lines | `docs/coding-standards.md`, 140 lines, 12 judgement rules | **ahead in depth** |
| Domain term approval | 59 terms; 56 carry a dated citation, 3 do not — convention, **not machine-checked**. Separately, `lint/rules/glossary-terms.js` lints code identifiers against what `_Avoid_` yields: 39 lines split on commas into ~75 usable terms (plus ~27 inert prose fragments), wired into `lint/local.js` with a test and a canary | `Approved:` date + citation required on every `type` row, check 15, enforced; **no avoided-term linting**, and this `GLOSSARY.md` has no `_Avoid_` entries to lint against | **split**: ahead on citation enforcement (cookout's is convention, ours fails a build), behind on avoided-term linting (theirs reaches identifiers, ours is prose-only). Neither side does both |
| Coverage on changed lines | `coverage:changed.ts`, per-line | tried: `elm-coverage` 0.4.1 fails on this project's `src/` + `app/` layout, so there is no measurement | **behind, with evidence**: not a missing decision, a missing tool |
| Browser / e2e tests | Playwright, sharded, coverage map | `avh4/elm-program-test`: 62 tests, including the quantity flow driven through the real update loop | **behind on a real browser; ahead on the last mile**: the model assertions are exact instead of DOM-shaped |
| Docs are checked as artefacts | ~1100 lines across `docs-*.ts`: examples **compiled**, regions extracted from source, anchors, images, URLs, cross-links, reference gaps | `scripts/doc-integrity.janet` checks 13–15: every link and anchor resolves, glossary citations, plus a canary that the add-a-page recipe still names real API | **behind in breadth, not in kind**: anchors are now checked here too, but code blocks are never compiled, and the recipe's `Reports` slice is deliberately fictional, so compiling it would mean shipping the fiction |
| CI pipeline depth | 9 static jobs, 6 test shards, Release gate, red-v1 revert | one `verify` job | **behind** |
| Canary harness | `canaries.ts`: 21 native rows plus 19 custom rule modules, each proven to fire on its own violation file | `scripts/self-test.janet`: 32 end-to-end evasions, each a real mutation to the *product* judged by the whole gate | **different shape, comparable strength**: cookout proves more rules fire; this proves the whole gate catches the evasion, which is the stronger claim per row but covers fewer rules because Elm has fewer rules to write |

## Depth: how strong is one guarantee

| Guarantee | cookout | this repo | Why |
| --- | --- | --- | --- |
| The shell cannot produce a message | not expressible: `never` is a TS fiction a `throw` defeats | `Shared.Msg = Never`, pinned by `tests/NeverTest.elm` (ADR 0019) | **ahead**: uninhabited type, not a convention |
| A domain value cannot be forged | branded `string`, erased by `as` | unexposed constructor; `Domain.Email` only via `fromString` (ADR 0005) | **ahead**: opacity survives to runtime |
| A `case` is exhaustive | `switch` + `noFallthroughCasesInSwitch` | compiler error, no `_ ->` allowed | **ahead** |
| No null / undefined | `strictNullChecks` | no such value exists in the language | **ahead** |
| Effects are one representation | Effect-runtime discipline, linted | `Cmd` in `src/`, `Effect` only in `app/Effect.elm` (ADR 0003) | **ahead**: one type, check 1 |
| A route cannot hold its own state | not expressible | `Factory.NoRouteState`, canary `canary/src/Route/Bad.elm` | **ahead** |

## Honest summary

**Breadth**: behind on coverage, a real browser, and doc-artefact checking. The
three are not the same kind of gap.

- *Coverage* is behind because the only tool fails on this project's layout. That
  is a missing tool, not a missing decision, and the row records the run that
  proved it.
- *A real browser* is behind on purpose. There is no HTTP server under test here:
  `elm-pages` owns routing and rendering, and `avh4/elm-program-test` already
  drives the one interactive flow through the real `update` loop and asserts the
  model. A Playwright suite would boot `elm-pages` and test it, not this code. The
  row stays "behind" rather than being argued away, and the map keeps it as an
  open question: an app built on this skeleton earns a browser suite when it has
  a server of its own to test.
- *Docs as artefacts* is behind in breadth. Cookout extracts regions from source,
  compiles every example, and checks images and URLs; this repo checks that links
  and anchors resolve and that the recipe still names real API. Two of those were
  added on 2026-12-11: intra-page anchors used to resolve by default because `#`
  sat in the `EXTERNAL` allowlist, so a renamed heading left a dead link nothing
  reported.
- *CI depth* is behind because a skeleton has one job's worth of work. The gate,
  the hook and the harness are the parts that matter; sharding six ways is for a
  repo with six shards of tests.
- *The pre-commit hook* is behind in breadth: cookout's six jobs include
  `tsc --noEmit` and a dependency-seam check. The Elm compiler covers
  type-checking (check 7 builds the real program), and there is no seam tool here
  because `elm.json` has no module graph to cruise. So the gap is real in count
  and narrow in substance.
- *The change-scoped check* is behind in selection: cookout picks *which* unit
  tests and browser shards a diff reaches. This repo has one suite, so it runs it
  all and cannot under-select. Different problem, honestly cheaper answer.

Three rows moved the other way on re-measurement, all from checking instead of
assuming:

- **ADR hygiene** was marked matched. Cookout refuses number *reuse* and permits
  gaps — it has **110** of them. This repo refuses reuse, gaps and edits to past
  ADRs. Verified by renumbering 0019 to 0020 and watching it fail.
- **Domain term approval** was marked "matched, narrower scope" and then over-
  corrected to "ahead". Both were wrong for the same reason: one mutation tests
  *this* repo's check, not whether the other side has a stronger mechanism.
  Cookout has no machine check that a citation exists — but 56 of its 59 terms
  carry one by convention, and separately its `glossary-terms.js` lints code
  identifiers against ~75 terms, with a test and a canary. So the row is split:
  ahead on enforcement, behind on avoided-term linting. Neither side does both.
- **Coding standards** was marked matched. 140 lines against 32, with twelve
  judgement rules. Ahead in depth.

The ratchet and the stage budgets also moved: they were marked matched while
neither did its stated job. Both now do. Four harness rows invoke the ratchet;
two invoke the budget report, added when a review pointed out that `grep budget
scripts/self-test.janet` was empty while this page claimed both were asserted.
That is the useful outcome of measuring instead of asserting: a "matched" verdict
that was describing a check that could not run.

**What this page cannot check about itself.** Every row above is Box 1 prose: the
gate verifies this repo's claims, and nothing verifies a row claiming something
about a sibling repo. Three separate errors here — matched-when-broken, then
ahead-when-split — were caught by a reader, not by a check. A row is honest only
as of the commit that wrote it.

**Depth**: ahead, and the reason is the language. Every "ahead" row is a claim
that costs a test in TypeScript and a type in Elm. ADR 0019 states this as the
repo's thesis: the same discipline, enforced one level lower.

**Net**: this skeleton is not weaker than cookout at any discipline it claims. It
checks less *infrastructure* and more *depth* per check. Every row that is behind
says why, and none of them is behind on a discipline the skeleton claims to hold —
with the standing exception of doc-artefact breadth, which is a real gap rather
than a deliberate trade.
