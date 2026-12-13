# 0024 — A class is checked at the source and at the output

## Context

ADR 0006 makes every class a typed value. That closes the misspelling: `Tw.bg_canvas`
compiles, `Tw.bg_canvasx` does not. It does not close two other ways a class can
fail silently.

**A class the extractor cannot see.** `elm-tailwind-classes` walks the Elm AST and
collects class names written *as syntax*. `classes (List.map Tw.p xs)` compiles,
renders the class names into the DOM, and extracts nothing, so no CSS rule exists.
The element is styled in markup and unstyled on screen, and the build is green.
Measured shapes that fail: `List.map`, a function parameter, a top-level constant,
`Maybe.withDefault`, a spliced list.

**A class Tailwind does not emit.** `Tw.raw "bg-missing"` is a literal, so it
extracts into the safelist, and Tailwind then emits no rule because `bg-missing`
is not a utility. Same green build, same unstyled element. A `Tw.raw` holding a
valid-but-unused property is the same hole from the other side: it generates a
rule nothing renders.

Both are the shape ADR 0010 exists to name: a claim ("every class has a rule")
with no box, written in the grammar of a guarantee.

## Decision

Two checks, both Box 2, because either alone can be fooled.

**At the source — `Factory.ClassesAreLiteral`.** A `classes` call must take a list
literal whose elements are: a generated value (`Tw.p`, `Theme.s4`), a generated
call with generated-or-literal arguments, a variant wrapping such a list
(`Bp.md [ ... ]`), a `Tw.raw` literal, or an `if`/`case` whose every branch
satisfies the same test. Anything else is reported at the expression.

The rule resolves names through the module lookup table, so a page-local `classes`
helper is not mistaken for the generated one, and `Html.Attributes.class` (already
banned by `Factory.NoRawStyle`) does not confuse it.

**At the output — gate check 11b.** A parser reads the built stylesheet the way a
browser does: for each rule, take the selector, unescape Tailwind's escaping
(`hover\:bg-x` is the class `hover:bg-x`), and compare whole class tokens against
every class in the built HTML. Two directions:

1. Every rendered class has a rule. Failing this is the user-visible bug.
2. The stylesheet carries no large surplus over what is rendered. Failing this is
   a bundle defect — Tailwind scanning a file it should not.

Direction 2 is a ratio, not a zero and not a constant. Some safelisted classes
legitimately never appear in a static build — `Account`'s signed-in row and the
`View order` link render only in states `elm-pages build` cannot reach. A fixed
number would be too tight as the app grows and too loose to catch the bug it
exists for, so the ceiling is 3× the rendered count (with a floor of 8), and the
failure message states the measurement. The over-shipping bug is a different
order of magnitude: measured at 1,845 surplus classes against 30 rendered.

**Why exact matching, and not a substring test.** The first version of this check
in a sibling repo asked `"'.' + name" not in css`. It passed a stylesheet with
`.border` deleted, because `.border-t` was still present. A check written to agree
with its input is not a check — it is a restatement. The parser is the entire
point of this ADR.

## Consequences

- A computed class fails in about a second, naming the expression, before a build.
- A missing or surplus rule fails after the build, naming the class and the page.
- The two are not redundant. The rule proves the *shape*; 11b proves the *output*.
  Deleted either one and there is a way through.
- Writing a class list is no longer a way to share styling. `Design.Tokens`
  exports functions taking children, not `List Tailwind` for callers to append to.
  This was a real change forced by the rule, and it is the better shape: a
  function that renders is harder to misuse than a list that composes.
- Adding a utility the generator does not name needs a `Tw.raw`, which needs a
  budget edit in `scripts/verify.sh`. That friction is deliberate.

## Evidence

- `canary/src/Violations/ClassComputed.elm` — the three unfaithful shapes; check 3
  asserts the rule fires on each.
- `scripts/check-classes-rendered.py` — the parser; its docstring records the
  substring bug it replaced.
- Measured: deleting `.mx-auto` from a built stylesheet fails 11b with the exact
  class; removing `source(none)` from `app/style.css` fails it with 1,842 surplus
  classes.
