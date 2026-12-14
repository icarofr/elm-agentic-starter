# 0026 — A check inside the gate is still a rule, or it is a spellchecker

## Context

ADR 0013 says every rule resolves names with `ModuleNameLookupTable` and never
matches text. That was written about `review/src/Factory/`. It was not applied to
the checks that live in `scripts/`, and the first two that needed it were both
about the raw-class escape hatch:

- **11c**, inside `scripts/verify.sh`: a 70-line Python `re.compile` that walked
  the tree counting `Tw.raw`.
- **11c-ii**, a `check-raw-literals.py` that has since been deleted: a second
  `re.compile` over the same spelling, asking whether a literal was repeated.

Both were claims about spelling, in a language whose contribution is names. Two
spellings defeated both, and each was a one-line edit:

```elm
import Tailwind as Tw exposing (Tailwind, raw)   -- `raw` is in scope
import Tailwind as T exposing (raw)              -- an alias, then a call

Tw.classes [ raw "max-w-2xl" ]     -- no `Tw.` prefix
Tw.classes [ T.raw "max-w-2xl" ]   -- no spelling a regex can predict
```

Measured on the version this ADR replaces: a module imported `raw`, spelled one
literal twice, and the location check counted **0 uses** while the literal check
printed `OK 0 Tw.raw literal(s), each spelled once and named`.

The escape was invisible to every other check, and that is what makes it worth an
ADR rather than a patch. The class still *extracted*, so the stylesheet was
byte-identical, so 11b ("every rendered class is defined") and 11d ("the
stylesheet is exactly the safelist") both stayed green. The gate agreed with
itself while a raw class sat in a page, which is precisely the arrangement
`Factory.NoRawStyle` exists to forbid.

**The harness made the same mistake.** Two `self-test.sh` rows covered 11c, and
both wrote the literal as `Tw.raw`. They proved the matcher worked on the form it
looked for, and proved nothing at all about the form it did not. A test that
shares a false assumption with the code under test is not a test of that
assumption.

## Decision

**11c and 11c-ii are one elm-review rule, `Factory.NoRawLiteralEscape`, and the
second script is deleted.**

A name lookup table is the compiler's answer to "which module defines this name",
so `raw`, `T.raw` and `Tw.raw` all resolve to `Tailwind`, while a caller's own
binding named `raw` does not. One `withExpressionEnterVisitor` pass answers both
questions the two regexes asked separately:

1. **Location and budget.** The call may appear only in `src/Design/Tokens.elm`,
   at most twice. This is reported per call site, so the error points at the page
   that should have named a token.
2. **Repetition.** Each literal string may be spelled once, anywhere, the token
   module included. This is a project-level fold, because the defect is a
   relation between two files and no per-module visitor can see it.

The halves stay together rather than becoming two rules because they canary the
same file and fail for the same class of reason, and because a single registry
entry is one thing to keep honest.

**The consequence for every future script is the rule, not this rule.** A check
that parses Elm belongs in `review/src/Factory/` even when it lives behind a shell
script, because "it is only a budget" is how both of these were justified.

## Evidence

- `canary/src/Violations/RawEscape.elm` — `Tw.raw`, an unqualified `raw` from
  `exposing (raw)`, and an aliased `T.raw` spelling one literal three times. The
  rule reports six findings: three location errors, one budget error, one
  repetition error, and the spelling list. The old matchers reported zero.
- `canary/src/AllowedRaw.elm` — registered as the rule's `falsePositive`. It
  imports `raw` and has a helper parameter named `raw`, and calls neither. A rule
  that matched text or counted identifiers would reject this file; the gate
  asserts it stays silent.
- `scripts/self-test.sh` — three `run_green` rows and three `run_one` rows. The
  green rows are the ones this ADR is actually about: without them, a rule that
  fired on the token module's second legitimate literal, or on a variable named
  `raw`, would have passed every rejection row in the file.
- Measured, before the fix: the repetition script printed `OK 0 raw literal(s)`
  on a tree with two `raw` calls in a page.
