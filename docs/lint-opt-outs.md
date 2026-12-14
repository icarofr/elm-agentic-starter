# Lint opt-outs

Every place this repo silences a rule, and why. Nothing is silenced silently:
`scripts/lint-opt-outs.janet` reads `review/src/ReviewConfig.elm` and fails when a
directory is ignored without a row here, or a row here names a directory the
config does not ignore.

That guard is why this file exists rather than the reasons living in a comment
next to the config — ADR 0014 deleted those comments, and a silenced rule whose
reason is gone is indistinguishable from a silenced rule nobody thought about.

## Ignored directories

`ReviewConfig.ignoredDirectories` applies to every rule in `config` through
`Rule.ignoreErrorsForDirectories`. Each entry is a directory Elm generates or a
re-export facade, both of which break "nothing unused" by construction rather
than by mistake.

| Directory | Why the whole directory is exempt |
| --- | --- |
| `src/Api` | The reserved home for `elm-graphql` output. Nothing generates it today and this scaffold declares no GraphQL dependency (ADR 0009); the entry exists so the directory is already ignored the day it is generated. |
| `.elm-pages` | `elm-pages`'s generated application entry point. Regenerated on every build; a finding is about the generator, not this tree. |
| `gen` | The reserved home for code generated from an API schema. Empty today for the same reason as `src/Api`: declaring the exemption is what makes adding a generator a visible manifest edit rather than an instant blind spot. |
| `.elm-tailwind` | `elm-tailwind-classes` writes the typed Tailwind API here: one definition per utility the package knows, about 14,700 lines. It is regenerated on demand and never edited, so a finding in it is a finding about the generator. Check 0 regenerates it before the gate reads any file, which is what keeps a fresh clone and a warm tree judged identically. |

The list is deliberately short. A directory of hand-written code is never exempt:
if a rule is wrong about a hand-written file, the rule is discussed in an ADR,
not silenced by path. Check 5 refuses any `ignoredDirectories` entry inside a
`source-directories` path unless it is named in `generatedOutput`, which is the
same four paths above (ADR 0009).

## Rules turned off entirely

None. Every rule imported in `ReviewConfig` is in `config`, and every rule in
`config` runs with its default severity. A rule that finds nothing today can
still find something tomorrow, which is the point of turning it on.

## Rules considered and rejected

These are not opt-outs: they were evaluated and not adopted. Recorded here so the
evaluation is not repeated every time someone scans the rule list.

| Rule | Findings | Why rejected |
| --- | --- | --- |
| `NoMissingTypeAnnotationInLetIn` | 26 (11 in `app/`, 15 in tests) | Every one is a `let` binding inside a total function (`padded`, `fraction`, `needle`). `NoMissingTypeAnnotation` excludes these on purpose because Elm's inference is sound there; annotating them adds noise without adding a guarantee the compiler did not already give. See ADR 0015. |

## Adding an opt-out

1. Add the entry to `ReviewConfig.elm`.
2. Add the row here with the reason.
3. Run `npm run verify`; check 18 fails if the two disagree.

A loosening that cannot be justified in one row of a table is a loosening that
should not happen: fix the code, or change the rule in an ADR.
