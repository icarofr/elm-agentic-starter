# 08 — Diff-based config guard: adopt or reject, with reasons

Type: task
Status: resolved
Blocked by: —

## Question

The notes repo's synthesis (docs/07-synthesis.md §4) concludes the Elm starter
has the **state-based** half of config guarding (check 5: no silence inside a
source dir, one `ignoreErrorsForDirectories`, no `ignoreErrorsForFiles`) and is
missing the **diff-based** half Cookout has
(`scripts/lib/lint-config-guard.ts`, which compares the config against the merge
base and requires a `Lint-approved-by` trailer to loosen).

The state-based guard only catches the silence spellings it enumerates. A future
elm-review API that silences by another name would pass. The diff-based guard is
a catch-all.

**The question is whether this repo should adopt a diff-based guard**, given:
- It requires git history and a merge base — awkward for a human working locally,
  fine for CI.
- It can false-positive on legitimate reorders.
- The repo has **no remote and no CI yet** (`.github/` exists, untracked).

**Resolve:** decide adopt / reject / defer, and if adopt, specify:
- what is compared (`ReviewConfig.elm`, `rendered-types.json`, `elm.json`),
- what counts as "loosening",
- what the approval mechanism is (`Lint-approved-by` trailer vs a dedicated
  `review/APPROVALS.md` vs a manual override file).

This is a grilling ticket because it is a process decision, not a code fact.

## Answer

**Adopted, CI-only, with a commit trailer as the approval mechanism.**

The human decision this ticket waited on is recorded elsewhere as `adopt_ci`:
the diff-based guard runs in CI and compares against the merge base, because that
is the only place a merge base reliably exists.

### What is compared

| File | What counts as loosening |
| --- | --- |
| `review/rule-registry.json` | fewer rules; fewer canaries, `falsePositive`, or `knownLimit` entries for any rule |
| `review/src/ReviewConfig.elm` | fewer `Rule` references; fewer `requiredRuleIds`; more `ignoreErrorsForDirectories` |
| `review/rendered-types.json` | a declared renderer removed; `nonRendering` growing |
| `elm.json` | a direct dependency removed |

### Why counts, not line diffs

A reorder is not a loosening, and a line diff cannot tell the difference. Per-file
counts are coarse on purpose: this is a tripwire, not a proof. The state check
(check 5) remains the precise half.

### Approval: `Lint-approved-by:` trailer

Read from the commit messages in the range, not from a file, so approval lives in
history and cannot be silently dropped. There is **no `--force` flag and no
environment-variable escape** — a local override is the first thing an agent
reaches for, and the point is that a human is in the loop.

### Why both halves are needed

The state check cannot see a loosening it has no rule for. The diff check cannot
say what the current shape should be — only that it got weaker. Check 5 answers
"is this acceptable now?"; the guard answers "did it get worse?".

### Verified to fail on purpose

Each loosening type was exercised in a scratch repo:

    remove a rule from registry  → FAIL rule count dropped 9 -> 8
    re-triage elm-ui as nonRendering → FAIL nonRendering gained ['mdgriffith/elm-ui']
    drop a direct dependency      → FAIL direct dependencies removed ['mdgriffith/elm-ui']
    add `Lint-approved-by:`       → OK loosening approved by `...`

### The honest limit

The guard is count-based, so it will miss a loosening that keeps counts equal —
for example, replacing a canary with a weaker one at the same path. That residual
is stated in the script's header. It is narrower than the state check's residual
(a silencing spelling nobody wrote a rule for), and the two fail differently,
which is the reason to have both.
