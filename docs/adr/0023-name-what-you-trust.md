# 0023 — The report must name what it trusts

## Context

Every Box 2 check in this repo answers "did the machine confirm the claim?". None
of them answers the question a careful reader asks next: **what did the machine
itself assume?**

Concretely, `docs/GUARANTEES.md` says `Money` is exact integer cents in an opaque
type, and that the compiler enforces no `null`. Both are true *of the Elm
program*. Both are false of the system the program runs on: the Elm compiler is
an unaudited hand-written program, the JavaScript engine is unverified, and
`scripts/verify.sh` runs `npx` packages fetched from the network. If the compiler
miscompiles, every Box 3 row is wrong at once.

This repo has never said that. The omission was found while reading CleverLang's
documentation, which opens with the opposite habit: `clever trust` prints, per
build, five categories.

| CleverLang | Meaning | This repo's nearest equivalent |
| --- | --- | --- |
| `proven` | settled for every input, by kernel or Lean | Box 3 — but only when the compiler can express the claim |
| `checked` | a runtime check remains, with a reason | nothing: remaining runtime risk is unlisted |
| `tested` | unproven, differentially tested | Box 2, but the report never says so |
| `assumed` | `extern`, `unsafe`, unproven laws | **nothing** — this is the gap |
| `trusted` | kernel, C compiler, linker, CPU | **nothing** — this is the bigger gap |

Two boxes were missing, not one. `assumed` and `trusted` had no home, so a reader
could not tell what the chain of evidence ultimately rested on.

## Decision

**`GUARANTEES.md` gains a `Trusted` section, and every row names its weakest
link.**

- A `Trusted` section lists, explicitly: the Elm compiler (unaudited, hand
  written), the JavaScript engine, `npx`-fetched tooling, and the fact that
  `elm-test` itself is the judge of the test rows.
- Each Box 3 row that depends on the compiler says so, rather than reading as an
  unconditional statement about reality.
- The distinction is stated once, plainly: **a Box 3 row is a claim about the Elm
  program, not about the machine it runs on.**

This does not weaken any check. It stops the report from implying an
evidence chain longer than the real one — which is the same discipline that
`docs/COMPARISON.md` applies to claims about cookout, applied to claims about the
compiler.

## Consequences

- A reader can now see the bottom of the stack, which is the point of a trust
  report.
- It becomes obvious why "the compiler proves it" is not the same as "it cannot
  happen": one clause is about source, the other about silicon.
- It makes the `Bend2` comparison fair. That project discloses that its compiler
  is 99% AI-written and unaudited; this one now discloses that its compiler is
  unaudited too, and hand-written. Both are honest; only one of them was saying
  so.

## Rejected

- **Generating the report from the build, as CleverLang does.** The right end
  state, and out of reach here: `verify.sh` has no proof objects to enumerate,
  only pass/fail per check. Recorded as an aspiration in the doc, not claimed.
- **Claiming `checked` coverage.** This repo removes checks rather than keeping
  them — there are no runtime guards to report, because Elm has no `unsafe`.
  Listing that honestly means saying the category is empty *for a reason*, not
  that it was audited.
