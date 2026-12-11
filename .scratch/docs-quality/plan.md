# Attack plan (execute top to bottom)

Each step has a checkable completion criterion. The gate (`npm run verify`) is
green at the end of every step that can affect it.

## Phase 1 — Establish the comment policy (planning)

1. **Census.** Count every comment; classify. ✅ done (1601 lines, 28%).
2. **Taxonomy.** Define Tautology / Excuse / Stale / Decision Record with the
   test for each, so the judgement is repeatable rather than taste. Criteria: a
   reader can apply it to a comment they have never seen.
3. **Ratchet design.** Decide how the ban is enforced without requiring every
   comment deleted in one PR. Criteria: adding a comment to a file not on the
   list fails `verify`; deleting from the list is a diff a reviewer can see.

## Phase 2 — Comment deletion (the win)

4. **Delete tautologies and stales** in `src/`, `app/`, `tests/`, `canary/`,
   `review/src/`. Criteria: for every deleted block, the information is either
   visible in the code or wrong.
5. **Extract decision records** to ADRs *before* deleting them. Criteria: no
   non-obvious decision is lost; each extracted block's content survives in an
   ADR or a doc, or is judged to be a tautology after extraction.
6. **Read the comments with a bulk pass** rather than file-by-file, so the
   judgement is consistent. Criteria: every file in the census reviewed; a
   written tally of kept/deleted per file.
7. **Measure the shed.** Criteria: a number, computed from git, not estimated.

## Phase 3 — ADRs

8. **Replace `docs/DECISIONS.md`** with `docs/adr/` one file per decision.
   Criteria: every live decision has a file; the narrative history and the
   rejected-alternative essays that add nothing are gone; `DECISIONS.md` is
   deleted or becomes a thin index.
9. **Index the ADRs** from `AGENTS.md` with a pointer that says *when* to read
   them. Criteria: an agent adding a page or a rule is pointed at the ADR set.

## Phase 4 — Enforcement

10. **`Factory.NoComment` rule** + canary + registry + `requiredRuleIds`.
    Criteria: check 1 rejects a new comment; check 3 proves it fires; check 4
    proves removal silences it.
11. **Ratchet file** (`review/comment-allowlist.json` or similar) with every
    surviving comment, and a check that the file has no stale entries (a file
    that no longer has comments must be removed from the list). Criteria:
    removing an entry and not deleting the comment fails.

## Phase 5 — Navigation

12. **`AGENTS.md` rewrite** as a router: one line per doc, each with the
    branch that triggers reading it. Criteria: every doc has exactly one
    pointer; no pointer restates the doc's content.
13. **`verify.sh` per-check doc** (`docs/GATE.md`) so the 900-line script does
    not get read whole. Criteria: `verify.sh` header points at it; the doc
    lists every check with the failure it prevents.
14. **De-duplicate `README.md`** against `CONVENTIONS.md`/`GUARANTEES.md`.
    Criteria: no paragraph repeated in two files; README becomes orientation.

## Phase 6 — Verification

15. **`/delete-comment` skill** in `.claude/skills/` or `.cursor/`: repeatable
    procedure with the taxonomy and the ratchet update. Criteria: someone can
    run it on a new repo.
16. **Gate green** from clean, self-test green, guard green. Criteria: all
    three exit 0, and the guard requires no `Lint-approved-by` (nothing was
    loosened) or names the loosening.
