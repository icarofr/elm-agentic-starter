# 0020 — A control's label is a claim the test suite must hold

## Context

Home shipped a button marked "Checkout" whose handler called
`Requests.loadOrders`, and OrderDetail shipped "Buy again" whose handler was
`( model, Cmd.none )`. Both were reachable from the demo's happy path, both were
visible to a user, and every check in the repo was green.

The gate could not see them, and the reason is structural rather than an
oversight. `Factory.NoDeadMessage` requires each `Msg` constructor to be
*produced* by some expression. A button produces it. Nothing asserted what the
message then *does* — so a message produced by a button and handled as a no-op,
or as an unrelated action, satisfies every rule in this repo. The rules are
about shapes; a wrong action has the right shape.

ADR 0012 already promises that the demo does not lie about working. A control
whose label disagrees with its handler is the same lie at a finer grain: the
page renders, the server responds, and the button does something other than
what it says.

## Decision

**A control's label is a claim, and a claim in the product is tested like one.**
Any `Msg` produced by a visible control has an `update` branch whose effect is
asserted by a test naming the label.

The two defects are fixed as follows, and the fix is deliberately smaller than
the label's promise rather than inventing an endpoint to justify it:

- **Checkout is removed.** Home lists and filters orders; it has no cart, so
  there is nothing to check out. Keeping the button and teaching it to reload,
  count, or hide rows would be three ways of keeping a label that lies. The
  honest fix is to delete the control and the message.
- **"Buy again" records the order** at the quantity shown, into
  `orderDetail.bought`, and the view renders the count. The fixture has no
  order-creation endpoint; inventing one to make the button feel real would
  trade a lying label for a lying API. Mutating visible state is the shape a real
  add-to-cart takes, and it is asserted three ways: a valid quantity records,
  a non-numeric quantity does not, and zero does not.

## Consequences

- A message no control produces now fails the build (`NoDeadMessage`), so the
  removal of `ClickedCheckout` is enforced rather than merely done.
- `scripts/self-test.sh` gains `run_user_break`, the inverse of `run_one`: it
  mutates the product, expects the gate to go red, and **names the check that
  caught it**. Naming the check is not decoration — a copy has no `.elm-pages/`,
  so `elm-pages build` fails there for environmental reasons and the gate exits
  non-zero whatever the mutation was. Asserting only "red" passes for every row,
  including ones that would ship.
- The budget, the ratchet and the canary harness all verify *shapes*. This ADR
  is the one place the repo asserts a *behaviour*, and it is the only check that
  can catch a control doing the wrong thing.
- The general rule this exposes: a rule over syntax cannot see a wrong action,
  exactly as ADR 0010 says a rule over one syntax cannot cover a second. When a
  guarantee is about meaning rather than shape, the test is the enforcement, and
  the gate has to be pointed at behaviour to notice it is missing.

## Addendum, 2026-12-11 — this decision is Box 1, not Box 2

The body above reads as though the label rule is enforced. It is not, and the
gap was demonstrable rather than theoretical: replacing the count in
`boughtSummary` so it reported `1` forever left `elm-test` at 43 passed and
`verify` at "All checks passed". A rendered string that disagrees with the state
behind it is exactly what this ADR forbids, and it shipped.

The reason is structural, and it is the same reason in the other direction. A
`Factory.*` rule sees *shapes*: a message that is constructed, a function that is
exported, a `Cmd` inside a render path. "The text this branch renders agrees with
the model" is not a shape. Elm's type system does not help either — a `String`
built by concatenation is total, so the compiler is satisfied by any string at
all. There is no rule to add here that would not be an AST shape pretending
to check meaning.

So the honest box is **Box 1: prose plus named tests**. What Box 2 would require
is a test that fails when the text lies, for each string a user reads. That is
reachable and partially reached:

- `boughtSummary`'s branch (`Not bought yet.`, the count, the latest id) now has
  four tests in `tests/ViewTest.elm`, including one that fails if the summary
  reports the oldest rather than the most recent order.
- The rule for new work is therefore narrower and checkable: **a view branch that
  renders text a user reads is covered by a test that names that text**, not by a
  convention that says so.

Two corrections to the record, both worth keeping because they show what the
first pass got wrong:

1. The claim "a control's label is a claim the suite must hold" was written as a
   guarantee and enforced only on the two defects that prompted it. A guarantee
   scoped to the case that revealed it is a fix, not a rule.
2. A review found this gap by mutating `boughtSummary` to report the oldest
   order. That mutation is unreachable in the running app — `bought` only ever
   holds the same order repeated, so `List.reverse` is the identity — yet the
   missing test was real. The count-capped-at-one mutation is the one that
   actually lies on screen, and it is the one now covered.

## Addendum, 2026-12-11 (second) — the rule is now enforced, and it found more

The first addendum said the rule was Box 1 and named the gap honestly. It was
still only a sentence: relabelling the Save button to "Delete account" left 46
tests passing and the gate green, because no test asserted the Account page's
button text. The five `Save` occurrences in `tests/` were all parts of
`ClickedSaveAccount`, a message name, not a rendered label.

That is the pattern this whole sequence has been about, one layer up: **each fix
was applied to the instance that revealed it.** Checkout and Buy again got tests;
the account buttons sat in the same tree, unexamined. A rule stated in prose does
not spread on its own, because nothing reads it.

So the rule is a check now. **Gate check 22** derives every `Tokens.button` and
`Tokens.link` label in `src/Page/` and requires each to appear in a
`Selector.text` assertion in `tests/ViewTest.elm`. It is bidirectional: deleting
an assertion fails it too.

Two things it caught that neither the review nor the previous fix named:

- `View order`, the link label on every order row, had no test.
- `Buy again` had a test of its *effect* (`bought` becomes non-empty) but nothing
  asserted the label a user clicks.

Counting a bare substring would have been blind in exactly the way that matters:
`"Save"` was already present five times in `UpdateTest.elm`. The check therefore
matches rendered-text assertions only, which is the difference between "the word
appears in the test suite" and "a test reads this word off the screen."

What check 22 still cannot do, and the reason the Box 1 entry stays: it proves a
label is asserted, not that the assertion is the right one. A test asserting
`Selector.text "Delete account"` would satisfy it while the button saved. That
residue is irreducible without evaluating meaning, and it is recorded rather than
papered over.
