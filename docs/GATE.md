# The gate

`npm run verify` runs `scripts/verify.janet`, which runs every check below. It is
the only command that answers "is this right?". `npm run build` is **not** the
gate: elm-pages runs its own bundled review config and exits zero while printing
findings.

Each check exists because something got past the gate without it. The "prevents"
column is the reason to keep it, not decoration.

| # | Check | Prevents |
| --- | --- | --- |
| 0 | `elm-pages gen` produced `.elm-pages/Main.elm`, and `elm-tailwind-classes gen` produced `.elm-tailwind/Tailwind.elm` | a fresh clone failing check 1 falsely: both directories are gitignored and are listed in `source-directories`, so without them the tree does not compile and `NoUnused` reports all of `app/` as unused (ADR 0025) |
| 1 | `elm-review --config review` over `src/` and `app/`, verdict from `--report json` | a violation written into the product; and a suppressed tree passing, because `elm-review suppress` exits 0 while findings exist |
| 2 | Every registry rule is in `requiredRuleIds` **and** in `config` | deleting a rule from the config to get green |
| 3 | Every canary fires its own rule; every `falsePositive` file is clean | a rule that stopped firing, and a rule that is over-broad |
| 4 | Removing any rule silences **that** rule's canary specifically | a canary that fails review for an unrelated reason, masking a dead rule |
| 5 | Dependency triage, plus `ignoredDirectories` confinement | an undeclared renderer; and silencing the whole application via `ignoredDirectories`, `ignoreErrorsForFiles`, or a second additive call |
| 6 | Every metadata asset path resolves in `public/` | a site whose build is clean and whose images 404 |
| 7 | `elm-pages build` compiles `.elm-pages/Main.elm` | a green gate over a program that does not compile: review parses, format prints, tests compile `tests/`, and nothing type-checks the generated entry point |
| 8 | Every declared API route wrote a real JSON body | `routes = []` next to a `fetch /api/orders`, which made the demo's happy path a 404 |
| 9 | Every path cited in `docs/GUARANTEES.md` exists | evidence pointing at a file that was renamed or deleted |
| 10 | `elm-format --validate` and `elm-test` | formatting drift, and a logic regression |
| 11 | Exactly one `.css` file exists, by literal path (`app/style.css`); it declares `@import "tailwindcss" source(none)`, is imported by `index.js`, and no stylesheet `<link>` is injected | a second stylesheet is a style channel no rule sees; a `<link>` is a copy the bundler does not own; and a bare import puts the generated catalog back in the bundle (ADR 0006, ADR 0024) |
| 11b | Every class in the built HTML has an **exact** rule in the built CSS, parsed by selector and unescaped, plus a surplus ratio | a class rendered and not styled: a `Tw.raw` naming no utility, or Tailwind's filesystem scan compiling the 14,700-line generated catalog into the bundle (175 KB before the fix; 8.9 KB and 132 rule blocks after, at 2.6 KB gzipped). A substring check passes a stylesheet with `.border` deleted while `.border-t` remains (ADR 0024) |
| 11c | `raw` — `Tw.raw`, unqualified via `import Tailwind exposing (raw)`, or aliased via `import Tailwind as T` — appears only in `src/Design/Tokens.elm`, at most twice, and no literal is spelled more than once **anywhere**, the token module included | an unguarded escape hatch is hand-written CSS with extra steps, and a repeated literal is a token that was never named. The two halves do not subsume each other: a location check passes a module repeating one literal six times, a repetition check passes a page writing one raw class inline. **This is `Factory.NoRawLiteralEscape`, a rule, after two regex versions of it failed to see an alias** (ADR 0024, ADR 0026) |
| 11d | The emitted stylesheet is **exactly** the safelist — set equality in both directions — and under a byte ceiling | an over-ship 11b cannot see: 175 KB and 2,058 rules to style the 30 classes the app rendered then, with 11b green. Also an under-ship: a `Tw.raw` that names no utility, which 11b misses when the token is on a route the build never renders (ADR 0024) |
| 12 | `docs/ADDING_A_PAGE.md` matches exports and routes | a recipe that sends an agent confidently down a path that does not compile |
| 13 | The comment allowlist matches reality, both directions | a listed file with no comments left (the ratchet rotting into a record of work never done) |
| 14 | Every doc pointer resolves | a renamed file costing an agent a full exploration loop, after which it distrusts the whole doc |
| 15 | Every `src/Domain/` type is named in `GLOSSARY.md`, every entry marked `type` exists, and every `type` row carries an `Approved:` citation | the glossary becoming a snapshot of the day it was written, and a wrong authority being ignored thereafter |
| 16 | No lint violation grows, keyed on `<file> <rule>` | a new violation paid for by deleting one elsewhere, and a rule turned on and then quietly regressing (ADR 0015) |
| 17 | ADR numbers are unique, gapless, each with exactly one index row; an edit that removes lines must carry a `Rewritten on YYYY-MM-DD, because …` header | two branches claiming the same number, a renumbered ADR losing a record, and history silently rewritten. The header is what distinguishes a declared correction from an erased one |
| 18 | Every `ignoredDirectories` entry has a reason in `docs/lint-opt-outs.md`, and vice versa | a silent exemption, and a stated reason whose exemption was removed |
| 23 | No row in `scripts/self-test.janet` calls `sed -i` | BSD and GNU `sed` disagree, so a row written on a Mac no-ops on Linux and reports a verdict it never earned. Measured on CI: one row in 52 failed as `DEAD ROW`, and it was the only one `sed -i` touched (ADR 0022) |

## The gate tests itself

`scripts/self-test.janet` mutates a throwaway copy of the tree once per documented
evasion and asserts the gate catches each one **for the stated reason**. A check
that fails for the wrong reason is as bad as one that passes: it teaches you to
distrust the gate. The table is 53 rows — 43 asserted to be caught, 2
asserted to *hold* (a legitimate loosening the guard must not refuse, e.g.
adopting a rule), 2 asserted to print an invariant, 3 asserted to turn the
gate red on a user-visible break, and 3 asserted to leave a correct tree green —
because a harness that can only assert failure cannot tell a working guard from
one that refuses everything, and one that only asserts failure cannot tell a
correct rule from one that also fires on correct code.

`scripts/lint-config-guard.janet` compares the guard surface (rules, canaries,
dependency triage, `generatedOutput`) against the merge base. Loosening it fails
unless a commit in the range carries:

    Lint-approved-by: <name or github handle>

There is no `--force`, deliberately: a local escape hatch is the first thing an
agent reaches for.

## Where the gate is weakest

Box 2 checks are still checks. The honest limits are listed in
`docs/GUARANTEES.md` §"Where the gate is weakest"; read that before citing the
gate as proof.
