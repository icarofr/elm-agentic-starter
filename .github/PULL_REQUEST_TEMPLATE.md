## What changed

<!-- One paragraph. If this adds a page, a rule, a route, or a dependency, name it. -->

## The boxes

State the box for any guarantee this PR adds or moves. A guarantee without a box
is a guarantee the reviewer is trusting.

- [ ] No Box 2 claim was added that is actually Box 1 (prose, convention, review)
- [ ] Any new Box 2 claim names the check **and** the canary that proves it fires
- [ ] I did not weaken a check to make something pass; the code changed instead

## The gate

- [ ] `npm run verify` passes locally
- [ ] `npm run self-test` passes (or I added a row because I added a check — see
      below)
- [ ] If I added a check to `scripts/verify.janet`, I added a row to
      `scripts/self-test.janet` with the failure text it must produce

## Loosening the guard

Tick only if this PR removes a rule, canary, triage entry, or dependency:

- [ ] The commit carries `Lint-approved-by: <name>`, and that person agreed

The diff guard fails the job otherwise. There is no override flag; that is
deliberate.

## Docs

- [ ] If behaviour changed, `docs/GUARANTEES.md` still says what is true, and any
      claim I could not machine-check is labelled Box 1
- [ ] Any file path or check number I cited exists and is correct

## What I could not verify

<!-- Honest, not rhetorical: the part of this change no gate covers. -->
