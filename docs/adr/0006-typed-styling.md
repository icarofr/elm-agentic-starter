# 0006 — Styling is typed classes, one stylesheet, no other CSS

Rewritten on 2026-12-13, because the substrate moved from elm-ui to
`elm-tailwind-classes` and the previous body described a decision the repo no
longer makes. The guarantee it recorded — raw CSS is unspellable — is preserved;
the mechanism changed. See ADR 0024 for the checks that replace it.

## Context

A raw `class` or `style` string is a design decision no compiler can audit. An
agent picking values picks a different `13px` next time, and spacing drifts page
to page. `elm-review` can see a `style` attribute; it cannot see a `.css` file at
all.

The starter originally answered this with **elm-ui**, which makes CSS
*unnecessary*: every attribute is an `Int` or a closed type, so `"margin-top:
13px"` does not compile. That was a real guarantee, and it was not enough. Three
things it could not do:

1. **A design token.** elm-ui has no `@theme`: there is no way to declare
   `--color-ink` once and have a compiler-checked name for it. Colours are
   `Element.rgb255 0x11 0x18 0x27` at each call site, which is a raw value with
   extra steps.
2. **Reuse across the HTML boundary.** elm-ui's `Element` is not `Html`. Every
   interop point needs `Element.html` / `Html.map`, and a package that emits
   `Html` (a markdown renderer, a form library, `elm-pages`' own `View`) cannot
   be composed into an `Element` tree without a laundering call.
3. **The ecosystem's styling.** Tailwind is what agents write fluently, and
   what a designer hands over. Refusing it means hand-porting every utility.

The migration target had one requirement the alternative did not: the class name
must be compiler-checked. A plain `Html.Attributes.class "bg-canvas"` compiles
with `bg-canvsa`, renders nothing, and ships.

## Decision

Styling is **`elm-tailwind-classes`**: a generated Elm API over a Tailwind v4
theme.

```elm
Html.div [ classes [ Tw.p Theme.s4, Tw.bg_simple Theme.canvas ] ] [ ... ]
```

`Tw.bg_simple Theme.canvas` is a value of type `Tailwind`. `Theme.canvas` is a
generated `SimpleColor`. A misspelling does not compile, and the value it names
is declared exactly once, in `app/style.css`'s `@theme` block.

`Design.Tokens` remains the only module that chooses values. Pages compose
tokens and never write a class.

### The extractor contract

`elm-tailwind-classes` does not run the compiler; it walks the Elm AST and
collects class names it can see **as syntax**. Measured on 0.6.4:

| Expression | Extracted? |
| --- | --- |
| `classes [ Tw.p Theme.s4 ]` | yes |
| `classes [ if big then Tw.p Theme.s8 else Tw.p Theme.s4 ]` | yes (both branches) |
| `Tw.raw "[grid-template-columns:1fr_2fr]"` | yes (a literal) |
| `classes (List.map (\sp -> Tw.gap sp) xs)` | **no** — silently empty |
| `classes [ Tw.gap arg ]` where `arg` is a parameter | **no** |
| `classes [ Tw.p topLevelConstant ]` | **no** |
| `classes (reusableList ++ [ ... ])` | **no** |

Every "no" compiles, renders the class into the DOM, and generates no CSS rule.
The element is styled in the markup and unstyled on screen, and nothing fails.

This has one architectural consequence worth stating on its own: **a class list
cannot be spliced or shared.** Reuse happens at the `Html` level — a function
that takes children — not by exporting a `List Tailwind` for callers to append
to. `Design.Tokens` was written with exported lists first; the rule below caught
it on the first run.

### Enforcement, in three layers

- **`Factory.ClassesAreLiteral` (Box 2, check 1)** rejects a `classes` call whose
  argument is not a list literal, or whose elements are not values, literal
  calls, literal branches, or `Tw.raw` literals. It names the exact expression.
- **Gate check 11b (Box 2)** parses the *built* CSS the way a browser does and
  requires both directions: every rendered class has a rule, and the stylesheet
  carries no large surplus. This catches what the rule cannot — a literal `Tw.raw`
  that is not a utility, or a `Tw.raw "bg-missing"` Tailwind silently drops.
- **`Factory.NoRawStyle` (Box 2, check 1)** still bans `class`, `style`,
  `classList`, `Attributes.attribute "style"`, and `Html.map` laundering of a raw
  attribute outside `Design.Tokens`.

### One stylesheet, named

`app/style.css` is the only `.css` file the repo permits, and check 11 allows it
**by literal path**. It holds what Elm genuinely cannot express:

- `@theme` — design tokens. No Elm value compiles to a Tailwind theme entry.
- `@layer base` — `body` typography. `body` is not a component.
- `@font-face` metric overrides (`size-adjust`, `ascent-override`), when a
  typeface is added. These are CSS descriptors with no Elm representation.

The rule `@import "tailwindcss" source(none)` in that file is load-bearing:
`.elm-tailwind/Tailwind.elm` is a 14,700-line catalog of every utility the
package knows, and Tailwind's default filesystem scan compiles all of it.
Measured before the fix: **175 KB and 2,058 rules for the 30 classes the app
renders.** After: 8.2 KB. Check 11b fails if the surplus returns.

`Tw.raw` — the escape hatch for utilities the generator has no constructor for
(container widths, arbitrary properties) — is confined to `Design.Tokens` by
check 11c, with a budget. An unguarded hatch is hand-written CSS with extra
steps.

## Consequences

- A design change is one edit in `app/style.css`'s `@theme` block; every page
  follows, and every name stays compiler-checked.
- Pages produce plain `Html`. There is no `Element`/`Html` boundary, so any
  package that renders `Html` composes without a conversion call.
- `renderedTypes` is `Html`, `Attribute` — one document model, not two.
- Three failure modes are now checked rather than assumed: a computed class
  (rule), a missing rule (11b), and a scanned generated file (11b budget).
- `Tw.raw` is the only string that can name a class without a type, and it lives
  in one audited file, twice.

## Alternatives rejected

- **elm-ui (the previous decision).** Guarantees no raw CSS, but cannot express a
  theme token, cannot compose an `Html`-producing package without laundering, and
  is not what a designer or an agent hands over. Kept as this ADR's history
  because its guarantee — "raw CSS is unspellable" — is the one this decision had
  to preserve, and it does, by a different route.
- **Plain `Html.Attributes.class` strings.** No compiler check; a typo ships
  unstyled. This is the failure the whole decision exists to prevent.
- **`rtfeldman/elm-css`.** Typed, and compiles to a stylesheet — but it injects a
  hidden `<span>` as the first child of every styled node, which shifts DOM
  sibling indices and breaks `:first-child`, `odd:`, and Tailwind's parity
  variants. Two systems both claiming the cascade is a precedence bug waiting to
  happen. It is also transitively installed by `elm-pages` but not importable
  (indirect dependencies cannot be imported), so it was never a real option here.
- **`matheus23/elm-tailwind-modules`.** Generates a module from a config file;
  a code-generation step with its own config language, and no extractor-contract
  check. `elm-tailwind-classes` derives from the source tree, which is what keeps
  the safelist and the code in one place.
