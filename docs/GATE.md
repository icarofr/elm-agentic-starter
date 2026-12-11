# The gate

`npm run verify` runs `scripts/verify.sh`, which runs every check below. It is
the only command that answers "is this right?". `npm run build` is **not** the
gate: elm-pages runs its own bundled review config and exits zero while printing
findings.

Each check exists because something got past the gate without it. The "prevents"
column is the reason to keep it, not decoration.

| # | Check | Prevents |
| --- | --- | --- |
| 0 | `elm-pages gen` produced `.elm-pages/Main.elm` | a fresh clone failing check 1 falsely: `.elm-pages/` is gitignored and is the only tree importing `app/Route/**`, so `NoUnused` reports all of `app/` as unused |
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
| 11 | No `.css` file anywhere; no stylesheet `<link>` injected | the AST rule cannot see a stylesheet, so the claim needs a filesystem check |
| 12 | `docs/ADDING_A_PAGE.md` matches exports and routes | a recipe that sends an agent confidently down a path that does not compile |
| 13 | The comment allowlist matches reality, both directions | a listed file with no comments left (the ratchet rotting into a record of work never done) |
| 14 | Every doc pointer resolves | a renamed file costing an agent a full exploration loop, after which it distrusts the whole doc |
| 15 | Every `src/Domain/` type is named in `GLOSSARY.md`, every entry marked `type` exists, and every `type` row carries an `Approved:` citation | the glossary becoming a snapshot of the day it was written, and a wrong authority being ignored thereafter |
| 16 | No lint violation grows, keyed on `<file> <rule>` | a new violation paid for by deleting one elsewhere, and a rule turned on and then quietly regressing (ADR 0015) |
| 17 | ADR numbers are unique, gapless, each with exactly one index row, and a past ADR is only ever appended to | two branches claiming the same number, a renumbered ADR silently losing a record, and an edit that rewrites what was decided |
| 18 | Every `ignoredDirectories` entry has a reason in `docs/lint-opt-outs.md`, and vice versa | a silent exemption, and a stated reason whose exemption was removed |

## The gate tests itself

`scripts/self-test.sh` mutates a throwaway copy of the tree once per documented
evasion and asserts the gate catches each one **for the stated reason**. A check
that fails for the wrong reason is as bad as one that passes: it teaches you to
distrust the gate. The table is 29 rows — 27 asserted to be caught, and 2
asserted to *hold* (a legitimate loosening the guard must not refuse, e.g.
adopting a rule), because a harness that can only assert failure cannot tell a
working guard from one that refuses everything.

`scripts/lint-config-guard.sh` compares the guard surface (rules, canaries,
dependency triage, `generatedOutput`) against the merge base. Loosening it fails
unless a commit in the range carries:

    Lint-approved-by: <name or github handle>

There is no `--force`, deliberately: a local escape hatch is the first thing an
agent reaches for.

## Where the gate is weakest

Box 2 checks are still checks. The honest limits are listed in
`docs/GUARANTEES.md` §"Where the gate is weakest"; read that before citing the
gate as proof.
