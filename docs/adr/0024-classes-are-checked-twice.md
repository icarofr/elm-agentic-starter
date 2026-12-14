# 0024 — A class is checked at the source and at the output

Rewritten on 2026-12-14, because the output half of this decision was one ratio
check when set equality is the correct instrument, and the layout primitives added
same day exposed a constraint on token signatures this record did not state.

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

**At the output — gate checks 11b and 11d.** A parser reads the built stylesheet
the way a browser does: for each rule, take the selector, unescape Tailwind's
escaping (`hover\:bg-x` is the class `hover:bg-x`), and compare whole class tokens.

11b compares the *rendered* classes against the stylesheet. Its failing direction
is the user-visible bug: a class in the built HTML with no rule.

11d compares the *safelist* against the stylesheet, as set equality, and fails in
both directions:

- **over-ship** — a rule whose class the safelist lacks. Under `source(none)` this
  is empty by construction, so a non-empty set means some source is being scanned
  again (a bare `@import "tailwindcss"`, a stray `@source`, a plugin). Measured
  before the fix: **175 KB and 2,058 rules to style 30 rendered classes**, with
  11b green throughout — the reason 11b alone is insufficient.
- **under-ship** — a safelist class with no rule. Tailwind refused a spelling the
  app names. 11b cannot see this, because it only knows classes that reached
  *this* build's HTML; a token on one route, behind a `case`, or in a component no
  page renders is invisible to it and visible here.

11b also keeps a ratio guard on surplus classes, because a static build cannot
render every state. It is the blunt instrument; 11d's equality is the sharp one.
The ratio is why 11b passed the over-ship: 1,845 surplus classes against 30
rendered is well inside 3×, and "surplus" was never the right question.

**Why exact matching, and not a substring test.** The first version of this check
in a sibling repo asked `"'.' + name" not in css`. It passed a stylesheet with
`.border` deleted, because `.border-t` was still present. A check written to agree
with its input is not a check — it is a restatement. The parser is the entire
point of this ADR, and 11b and 11d share it deliberately: the chain
"rendered ⊆ stylesheet == safelist" is only sound if both agree on what defines a
class.

## Consequences

- A computed class fails in about a second, naming the expression, before a build.
- A missing or surplus rule fails after the build, naming the class and the page.
- The checks are not redundant. The rule proves the *shape*; 11b proves what the
  built HTML needed; 11d proves the stylesheet is exactly what the app names.
  Delete any one and there is a way through.
- Writing a class list is no longer a way to share styling. `Design.Tokens`
  exports functions taking children, not `List Tailwind` for callers to append to.
  This was a real change forced by the rule, and it is the better shape: a
  function that renders is harder to misuse than a list that composes.
- **A layout primitive cannot take a `Theme.Spacing`.** The natural signature
  `stack : Theme.Spacing -> ...` is rejected, correctly: `Tw.gap spacing` with a
  parameter extracts nothing. The primitives take closed types (`Space`, `Align`,
  `ColumnCount`, `Measure`) and `case` over them inside the class list. Measured:
  a `stack` taking `Theme.Spacing` rendered `gap-4` for `S5`, and `gap-5` was never
  generated. That is a real constraint on the API, and it is why the primitives
  are the shape they are.
- Adding a utility the generator does not name needs a `raw`, which needs a
  budget edit in `Factory.NoRawLiteralEscape`. That friction is deliberate, and
  the rule adds a second condition: each literal may be spelled only once, so a
  `raw` cannot become a de-facto constant repeated in the module that is allowed
  to hold it.
- **The check is a rule, not a script, because it asks about resolution.** This
  was a measured correction: two text checks matched `Tw\.raw`, and
  `import Tailwind exposing (raw)` or `import Tailwind as T` made both report
  zero uses while the class generated normally. A rule with a name lookup table
  resolves every spelling to the defining module, which is a claim a regex cannot
  make (ADR 0026).

## Evidence

- `canary/src/Violations/ClassComputed.elm` — the three unfaithful shapes; check 3
  asserts the rule fires on each.
- `scripts/check-classes-rendered.py` — the parser; its docstring records the
  substring bug it replaced.
- `scripts/check-css.py` — check 11's five questions: one named stylesheet, the
  Tailwind import, the `source(none)` clause, the `index.js` import, no injected
  `<link>`. Each fails by name in the self-test.
- `scripts/check-css-exact.py` — 11d's set equality and byte ceiling.
- `review/src/Factory/NoRawLiteralEscape.elm` — 11c: location, budget and
  repetition in one name-resolving pass.
- `canary/src/Violations/RawEscape.elm` — `Tw.raw`, unqualified `raw` and aliased
  `T.raw` spelling one literal three times; the rule reports all three.
- Measured: deleting `.border` from a built stylesheet fails 11b with the exact
  class while `.border-t` remains; removing `source(none)` fails 11d with 1,827
  over-shipped rules; a `Tw.raw` naming no utility fails 11d as under-shipped.
