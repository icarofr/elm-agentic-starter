# 0025 — Generated code is produced before the gate reads

## Context

Three directories are generated, gitignored, and listed in `elm.json`'s
`source-directories`: `.elm-pages` (the framework's entry point), `src/Api`
(reserved for schema-generated modules, empty today), and `.elm-tailwind` (the
typed Tailwind API).

A fresh `git clone` therefore does not compile. The first `npm run verify` failed
with 15 findings that were artifacts of missing files rather than defects in the
product: `NoUnused.Modules` read `app/Route/**` as unused because the generated
`Main.elm` — the only module that uses them — did not exist.

A gate whose verdict depends on build leftovers judges the working copy, not the
code. That is the failure this ADR records.

## Decision

**Check 0 generates every source-directory dependency before any check reads a
file.** Both generators are deterministic and take about a second:

- `elm-pages gen` → `.elm-pages/Main.elm`
- `elm-tailwind-classes gen` → `.elm-tailwind/Tailwind.elm` and the safelist

Each is fail-closed: if the generator does not produce its expected file, the
gate stops rather than letting later checks hand down a verdict on an incomplete
program. Both log to a file that is printed on failure, so a generator error is
one line away from the check that needed it.

Order matters. `elm-tailwind-classes gen` must run before every compile, because
`import Tailwind` is a MODULE NOT FOUND until it has, and before every CSS check,
because the safelist is its output.

## Consequences

- A fresh clone and a warm tree produce the same verdict. This is the only
  property that makes a gate worth trusting, and it was false before.
- `npm run verify` in CI needs no separate bootstrap step; the gate is its own
  bootstrap.
- Adding a fourth generated directory means one more check 0 block and one more
  `generatedOutput` entry in `review/rendered-types.json`. Check 5 refuses an
  unlisted one, so the coupling is visible.
- Generation is not cached by the gate. A second of work is cheaper than a
  staleness class of bug, and the generators are fast enough that caching would
  be the more expensive decision to maintain.
