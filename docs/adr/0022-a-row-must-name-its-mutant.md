# 0022 — A harness row must name the test that catches its mutant

## Context

ADR 0021 added `tests/SequenceTest.elm` and a `self-test.sh` row to prove it was
load bearing. The row broke the save-success branch:

```bash
mutate "s|, error = Nothing }|}|" src/Page/Account.elm
```

and asserted the gate printed `elm-test failed`.

The row reported `CAUGHT`, and the gate did fail, so nothing looked wrong. But
the substitution was unanchored, and two lines in `src/Page/Account.elm` end in
`, error = Nothing }`: the type-into-draft branch and the save-success branch.
Both were mutated. `tests/UpdateTest.elm` has a single-step test —
`typing clears a previous error` — that covers the first branch, so the suite
went red for a reason that had nothing to do with sequences.

Deleting `tests/SequenceTest.elm`, then applying the mutation, still left
`elm-test` failing. The row was green whether or not the thing it claimed to
prove existed, which is the same defect as a dead row: a verdict that does not
follow from the stated cause.

Two structural reasons made this invisible:

1. `run_one` asserted the substring `elm-test failed`, which every test failure
   produces. It could not distinguish one failing test from another.
2. `scripts/verify.sh` collapsed the whole suite to a boolean and discarded the
   names, so no row could have asserted a specific one even if it wanted to.

## Decision

**A row that claims an assertion catches its mutant names the test.**

- `verify.sh` prints the failing test names: `elm-test failed: <name>, <name>`.
- A compile failure prints `elm-test did not compile: the type-level guard
  fired` instead, because a type error and a failed assertion are different
  mechanisms and a row should say which one it exercises.
- `self-test.sh` rows that target an assertion pin the exact test name. Rows
  that target the type system pin the compile wording.
- Mutations are anchored to the narrowest string that identifies the intended
  branch, never a fragment that also matches sibling branches.

The rule generalizes past this one row: the harness now has a *dead row* guard
(the mutation must change a file) and this is its sibling — the mutation must be
caught **for the stated reason**. A row can be alive, caught, and still not mean
what it says.

## Consequences

- The save-success row now depends on `SequenceTest.elm`. Delete the suite, apply
  the mutation, and the single-step tests stay green at 51/0 while only the
  sequence test fails. Confirmed by hand.
- Three further rows were pinned to the tests that actually catch them; one was
  found to be caught by the compiler, not a test, and now says so.
- A future refactor that renames a test breaks its row loudly. That is intended:
  the coupling is the assertion.

## Rejected

- **Asserting on total test counts.** Confirms nothing about cause, and drifts.
- **Comparing full `elm-test` output.** Whitespace- and ordering-fragile; the
  test name carries the same information.
- **A separate suite-level exit code per file.** `elm-test` does not expose one,
  and the name already identifies the suite.
