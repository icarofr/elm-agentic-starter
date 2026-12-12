# 0021 — A sequence is a test shape, and this repo had none

## Context

An audit against `agentlanguages.dev` and a TypeScript agent-stack thread
(`tear`, specifically) produced one finding that survived scrutiny: a test that
takes one step cannot see a defect that depends on what happened before it.

The repo had 50 tests, all single-step. `DomainTest` fuzzes inputs, which is the
property-based half, but nothing sent two messages in order and checked the
result. That gap was not theoretical. Removing `error = Nothing` from
`SucceededSaveAccount` in `src/Page/Account.elm` produces this:

- type an invalid address, submit → the page shows the parse reason
- fix it, submit successfully → the email is stored
- sign out → the page still renders the old parse reason

Every one of the 50 tests stayed green. `ViewTest` renders the account page and
`UpdateTest` drives `SucceededSaveAccount`, but no test ever combined a failure
and a success, so the stale field was never observable to the suite.

This is the same failure as ADR 0020's button, one level down. There, a rule
could not see a wrong *action* because it only checked that a message was
produced. Here, a test could not see a wrong *state* because it only checked one
transition. In both cases the check had the wrong shape for the defect, and the
gate stayed green.

## Decision

**`tests/SequenceTest.elm` drives ordered rounds through `Update.update` and
asserts on rendered text.**

The dividing line, taken from model-based testing and worth stating because it
decides where future tests go:

> If the right answer for one input is knowable without history, assert it in one
> step. If it depends on what happened before, drive the sequence.

Eleven tests, chosen for the flows where state accumulates:

- Account: failure → success → sign-out; failure → typing; failure → success;
  failure → failure.
- Home: failure → reload; failure → success; load → search.
- OrderDetail: quantity → buy; buy × 3; zero-quantity × 2.
- Through `ProgramTest`: load → filter → clear filter.

Assertions are on rendered text rather than only model fields, because a stale
field nobody renders is not a defect — that rule is ADR 0020's, applied here.

## Consequences

- The stale-error mutation now fails the build. A `run_user_break` row plants it
  and requires `elm-test failed`, so the suite cannot be deleted quietly.
- No new dependency. `tear`'s model tests shrink, replay from a token, and
  schedule concurrency; this does none of that. What it has instead is the rest
  of the gate: `elm-test` runs it, check 22 can see its labels, and the compiler
  removes the concurrency class outright, because an Elm `update` cannot race
  with itself.
- **The remaining hole is recorded, not closed.** Eleven sequences cover the
  flows that exist, not every interleaving. Property tests generate inputs;
  model-based tools generate *action orders*. Nothing here generates an order, so
  a defect that needs an order nobody hand-wrote is still invisible. That is Box
  1 in `docs/GUARANTEES.md`, and closing it would mean adding a generator, not a
  test.
- The comparison against the stack that prompted this is `docs/AGENT-STACKS.md`.
  The short verdict: the catalogue is 69 languages reconstructing, for other
  runtimes, properties Elm's compiler provides; the one idea worth importing was
  the test shape, and it was.

## Corrections

Corrected on 2026-12-12 by ADR 0022. This ADR says "the repo had 50 tests" and
"every one of the 50 tests stayed green". Counted at the parent of the commit
that wrote this ADR, the suites held **48** tests (Domain 8, View 22, Update 13,
Contract 4, Never 1), and 51 at the commit itself counting later additions. The
number was wrong when it was written, not stale.

The claim it supports is unaffected — no test combined a failure with a success,
so the stale field was invisible — but a count is checkable and this one was not
checked. `docs/GUARANTEES.md` no longer repeats it; it states the property
("every test applied exactly one message") instead of a number that can drift.
The row guarding this is also pinned to the name of the sequence test that
catches the mutant, so it can no longer pass for the wrong reason.
