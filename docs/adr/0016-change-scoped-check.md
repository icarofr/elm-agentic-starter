# 0016 — The fast check runs what the change reaches

## Context

`scripts/verify.sh` runs sixteen checks over the whole tree and takes ~23s. That
is fine for a merge gate and hopeless for a commit hook: nobody runs a 23s
command before each commit, and an agent that skips it is the normal case.

Cookout's ADR 0170 answers the same problem: a local check that runs *only what
the change reaches*, so it is cheap enough to be mandatory, and CI is where the
whole tree runs.

The economics matter more than the seconds. A check that is too slow to run is a
check that is not run; a check that is not run is a comment.

## Decision

Two commands, differing only in scope:

- `npm run check` — **change-scoped**. Runs the checks whose inputs the diff
  touches, always ends with a `RESULT: PASS` / `RESULT: FAIL (<names>)` line, and
  takes about a second on a typical change.
- `npm run verify` — **whole tree**, all sixteen checks. Unchanged, and what CI
  runs.

The mapping is explicit, not inferred: a change to `src/` or `app/` runs
`elm-review` and the format check; a change to `review/src/` additionally runs the
canary gate (checks 2–4) because a rule edit can only be judged by its canary; a
change to `scripts/verify.sh` or `docs/` runs the corresponding doc checks; a
docs-only change runs no Elm check at all.

`check` **fails closed**: an unrecognised path runs everything rather than
nothing. The failure mode of over-running is a slow commit; the failure mode of
under-running is a violation landing on the default branch.

## Consequences

- The pre-commit hook (ADR 0018) calls `npm run check`, which is why it can
  afford to exist.
- CI keeps running `verify` with no scoping, so the diff-based selection is
  never the last word on whether the tree is sound.
- `check` reuses the same scripts as `verify` rather than reimplementing them. A
  check that exists in only one of the two is a drift bug.

## Amendment (2026-12-11) — the check count

The body above says "all sixteen checks". That count is now stale: `verify.sh`
runs nineteen, numbered 0–18. The decision is unchanged — `verify` still runs
everything, and `check` still selects — but the number is deliberately not
repeated here again. `docs/GATE.md` is the authoritative list, and both
`scripts/verify.sh` and `CONVENTIONS.md` §G1 now point at it rather than caching
a count that rots.

This is the second time a cached count drifted (the `verify.sh` header claimed
"Ten" while twelve were listed and nineteen ran). The pattern is the finding, not
the number: **a list of checks belongs in exactly one place.**
