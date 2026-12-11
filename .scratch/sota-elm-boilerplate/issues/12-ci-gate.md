# 12 — CI: make the gate unavoidable

Type: task
Status: resolved
Blocked by: 01, 03, 05

## Question

`.github/` exists but is untracked; there is no remote. The gate is real, but it
only runs when a human or agent types `npm run verify`. For a factory whose
thesis is "machine-checked, not agent-honoured", a gate that is not wired to the
build is a Box 1 gate.

**Resolve:**
1. Write `.github/workflows/verify.yml` running `npm ci && npm run verify` on
   push/PR, with a pinned Node and Elm version.
2. Make the workflow fail-closed: no `continue-on-error`, no `|| true`.
3. Decide whether ticket 08's diff-based guard runs here (it needs a merge base,
   which CI has).

Deliverable: a workflow file that reproduces `npm run verify` exactly, plus a
note in `AGENTS.md` that `verify` is the only source of truth and CI runs it.

## Answer

**`verify` runs in CI on every push and PR, fail-closed, and the diff guard runs
after it.**

`.github/workflows/ci.yml` has two jobs:

1. **`verify`** — installs the Elm compiler explicitly (`setup-node` does not
   provide it, and `npx elm` would download a version `elm.json` does not pin),
   runs `npm ci`, then `npm run verify`. No `continue-on-error`, no `|| true`, no
   conditional that can turn a skipped step into a success.
2. **`guard`** — `needs: verify`, checks out with `fetch-depth: 0` (without full
   history the guard cannot find a merge base and reports SKIP, and a guard that
   silently skips looks healthy), and runs
   `scripts/lint-config-guard.sh` with an explicit base: `origin/<base_ref>` on a
   PR, `HEAD~1` on a push to main.

The old workflow's final `npm run build` step is gone. It was confusing rather
than wrong — `verify` check 7 already builds — and a second build that can only
re-run the same compile is a step whose purpose has to be explained.

`AGENTS.md` now says `verify` is the only source of truth and that CI runs it,
including the one thing CI catches that local runs do not: a `Lint-approved-by`
trailer is required to weaken the guard.

**Not verified end to end.** This repo has no remote, so the workflow has not run
on GitHub. The command sequence is what `verify` + the guard do locally, and the
workflow's only novel pieces are `setup-elm` and the `fetch-depth` setting.
