# 0018 — The commit hook runs the fast check; nothing lands unguarded

## Context

Cookout's `lefthook.yml` is the load-bearing piece: it formats and lints staged
files, judges the *formatted* text so the rule counts match what is committed, and
`stage_fixed: true` so the fix is part of the same commit. Its ADR for the lint
guard makes the point that a check which lives only in CI is discovered too late.

This repo has no hooks at all. `verify.sh` exists and is green, but nothing makes
it run before a commit, so in practice it runs when someone remembers.

## Decision

A **git hook**, installed by `npm run hooks`, running on `pre-commit`:

1. `elm-format --validate` on staged `.elm` files.
2. `scripts/lint-ratchet.py` — the zero-findings review plus the ratchet.
3. `scripts/verify.sh`'s doc-integrity checks (13–15) and the ratchet (16) are
   cheap; the expensive compile is not. The hook calls `npm run check`, which
   selects (ADR 0016) and **fails closed**.

The hook is plain POSIX shell in `scripts/hooks/pre-commit` plus an installer, so
there is no new dependency and no `node_modules` requirement for the hook to
exist. A hook that needs its own package manager to bootstrap is a hook that is
missing on a fresh clone.

`git commit --no-verify` still works. That is deliberate: an escape hatch that
exists and is visible beats a hook people disable by deleting it.

## Consequences

- `npm install` prints the one-line instruction to run `npm run hooks`; it does
  not run automatically, because silently mutating `.git/hooks` on install is
  surprising.
- A hook failure prints what to do, not just a stack trace.
- The hook does **not** run `elm-test` (too slow for a commit) or the build. Those
  stay in `verify` and CI; the hook catches the class of error that is cheap to
  catch and expensive to discover late.
