# 0015 — Elm keeps zero findings; the ratchet exists for rule adoption only

## Context

Cookout's `lint-ratchet.ts` with `lint-baseline.json` is the right shape for
TypeScript: the linter finds hundreds of violations, so you record the count per
`<file> <rule>` and refuse any growth. It lets you turn a rule on before the code
is clean.

Elm's situation is different in one decisive way. `elm-review` findings here are
**zero**, enforced by gate check 1 over the whole application. A zero-findings
gate is strictly stronger than any baseline: a baseline permits N violations, and
zero permits none.

So the two cannot both be the day-to-day rule. A ratchet whose baseline is empty
proves nothing; a ratchet with a non-empty baseline would mean relaxing check 1,
which is weaker than what already exists.

## Decision

**Check 1 stays at zero findings.** The ratchet is not the enforcement mechanism
for the application; it is the mechanism for **adopting a new rule**:

1. Enable the rule. It finds N violations.
2. `python3 scripts/lint-ratchet.py --write` records them.
3. The door is now shut: no new violation of that rule can appear, because
   check 1 requires zero for everything else and the ratchet requires *no growth*
   for this one.
4. Fix the recorded violations at leisure; each `--write` locks the shrink in.

The ratchet also refuses a **new key**: a violation in a file that had none is a
raise from 0, even if the total count is unchanged. That is the difference from a
global ceiling, and it is the whole reason for keying on `<file> <rule>`.

## The Elm advantage this exposed

Adding `NoMissingTypeAnnotationInLetIn` found 26 violations: 11 in `app/`, 15 in
tests, all in `let` bindings inside total functions (`padded`, `fraction`,
`needle`). Those are the declarations `NoMissingTypeAnnotation` deliberately
excludes because Elm's inference is already sound there, and annotating them adds
noise without adding a guarantee the compiler did not already give.

`NoPrematureLetComputation` found **zero** and was adopted outright.

That asymmetry is the point: in TypeScript a new rule is usually adopted through a
baseline because the codebase cannot reach zero. In Elm, most candidate rules
either find nothing (adopt now) or find only inference-noise (reject). The ratchet
exists for the narrow middle ground, and the fact that it is narrow is itself
evidence for the compiler's strength.

## Consequences

- Do not baseline a violation in `src/` or `app/` to make the gate green. Fix it.
  The baseline file staying `{}` is the correct state and check 16 warns if it
  ever grows without a matching rule addition.
- The baseline **file** is itself policed: `lint-ratchet.py` compares the working
  baseline against the one at `origin/main` (then `main`, then `HEAD`) and fails
  when a count rises. Without that, raising the baseline would look exactly like
  a legal shrink on every later run. The comparison needs git history, so an
  evasion row that raises the baseline first `git init`s its throwaway copy.
- A rule whose only findings are `let`-annotation noise is rejected, not
  baselined: see this ADR for the precedent.
- The baseline is committed, never deleted, and `--write` is a whole-tree run.

## Correction — the guard must tell adoption from loosening

An earlier version of this check compared every baseline count against the base
ref and refused any growth. That looks like the right guard and is in fact the
opposite of the mechanism this ADR describes: step 2 above is *a baseline that
grows*, so the guard refused the one move the ratchet exists to permit. `--write`
would write a file that the very next run rejected. Adoption was impossible and
the ratchet had no legal job at all.

The guard now distinguishes two raises by asking whether the rule was already on
at the base ref, read from the `config` list (`rules_on`):

- **Rule already on** — a count that grows is a loosening, and it fails. This is
  the hole the guard was added for.
- **Rule newly on** — a count that appears is an adoption, and it is allowed.
  This is step 2 of the mechanism above.

`requiredRuleIds` is deliberately not used here: it names only the factory rules
the registry owns, so vendored rules such as `NoUnused.Variables` would be
misread as newly adopted and a real loosening would pass.

The lesson generalises past this file: a guard written from the *shape* of another
repo's tool, without re-deriving what the tool is for, can invert the thing it
was copied from. The measure of this check is not that it resembles Cookout's; it
is that adoption works and loosening is refused, and `scripts/self-test.sh`
asserts both.
