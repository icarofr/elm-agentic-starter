# 0017 — A slow stage is a defect, never a failure

## Context

Once the gate is enforced, its wall time becomes a target. Agents optimise the
thing they are measured on, and the cheapest way to make a check fast is to make
it check less. If `verify` fails when it takes longer than a budget, the
incentive is directly against the guarantee.

Cookout's `budgets.ts` is explicit about this: it reports each stage against the
median of its last ten runs, `RESULT: PASS` or `RESULT: FAIL (<stages> over
budget)`, and an over-budget stage **is a defect ticket, never a failure on time
alone**.

## Decision

A stage budget is a **measurement**, not a gate:

- `scripts/budget.py` records the wall time of each named stage to
  `.git/verify-times.log` (shared by every worktree, never committed).
- Reporting compares the median of the last ten runs against a fixed budget:
  pre-commit 2s, change-scoped check 2s, whole-tree `verify` 30s.
- It always exits **0**. A stage under ten recorded runs is reported as
  unjudged, not as passing.

The budgets are chosen from measured reality, not aspiration: `verify` takes
about 23s today, so its budget is 30s and it will fail the budget only when
something has genuinely regressed.

## Consequences

- Making `verify` slower is a visible defect in a report, not a red build, so
  nobody is rewarded for weakening a check to hit a number.
- Recording never fails and never slows a run: a failure to write the log is
  ignored silently.
- A budget is adjusted only with an ADR recording why the new number is correct,
  not to make a report green. Raising a budget to silence a regression is the
  same mistake as baselining a violation.

## Addendum — 2026-12-11: every budgeted stage must have a recorder

The report listed `pre-commit` and `verify` and recorded neither. The hook runs
`scripts/check.sh`, which records itself as `check`; `verify` was never timed at
all. So the report described two stages that could never be judged and omitted
the one that actually ran — a measurement tool measuring nothing is worse than
no tool, because it prints `PASS`.

Fixed by making the correspondence an invariant: `verify.sh` records `verify` on
exit, and the `pre-commit` budget is gone because `check` already covers that
wall time. A stage with no recorder is a number nobody updates, so the list now
holds exactly the stages that record themselves.
