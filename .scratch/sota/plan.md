# Attack plan — close every gap to cookout

Ordered. Each step has a completion criterion, and every new check must be proven
to bite before it counts.

## Phase A — make the gate cheap enough to be mandatory

1. **`elm-review` JSON → per-(file, rule) counts.** A script that reads
   `--report json` and emits `{"<file> <rule>": count}`. Criteria: two runs on an
   unchanged tree produce identical output, byte for byte.
2. **`review/lint-baseline.json`** committed, shrink-only, refusing a raise on a
   rule that is already on. Criteria: adding one violation to a file fails; the
   failure names the file and the rule.
3. **Pre-commit hook** (`lefthook`), running format + the ratchet on staged
   Elm files, judging the formatted text. Criteria: a staged violation blocks the
   commit; a clean commit passes in under ~2s.
4. **`npm run check`** — change-scoped, `RESULT: PASS|FAIL` verdict. Criteria: a
   docs-only change runs no Elm checks; an `src/` change runs the rules.

## Phase B — discipline the docs the way cookout does

5. **ADR hygiene**: numbers unique, append-only (a modified existing ADR fails
   unless the change is an added section). Criteria: two files with `0003-` both
   fail; editing a past ADR's Decision fails.
6. **`docs/lint-opt-outs.md`**: every rule turned off or loosened, with a reason,
   and the guard refuses a new entry without a `Lint-approved-by:` trailer.
7. **`docs/coding-standards.md`**: the judgement calls no check makes, split out
   of `CONVENTIONS.md` (which stays the box reference).
8. **Glossary approval discipline**: a term is approved only with a dated
   decision cited; unapproved terms are labelled. Criteria: a new `src/Domain`
   type whose glossary row has no citation fails.

## Phase C — budgets and hygiene

9. **Stage budgets**: record pre-commit and `verify` wall times; report median of
   last 10; over budget is a defect, never a failure. Criteria: the report prints
   a verdict and never changes the exit code of `verify`.
10. **Hygiene**: no gitlinks, doc pointers (have), ADR numbers (have), comment
    ratchet (have). Criteria: each check has a self-test row.

## Phase D — the Elm-only advantage

11. **Find and implement one guarantee cookout cannot have.** Candidates: a rule
    proving every `preRender`/`ActionData` path is total; a type-level page
    registry so a route that is not in the nav cannot compile. Criteria: the
    guarantee is (a) proved by the compiler or a check, (b) written up in an ADR
    with the cookout comparison, (c) in the table.

## Phase E — verification

12. **Extend the evasion harness** for every new check. Criteria: 18 → all rows
    green.
13. **Fill the comparison table** with an evidence link per row. Criteria: no row
    without evidence; rows we lose are labelled Box 1 and kept visible.
14. **Clean-tree gate green** + commit.
