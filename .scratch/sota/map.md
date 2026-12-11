# Map — state of the art, not weaker than cookout

Label: wayfinder:map

## Destination

`elm-factory-starter` is at least as strong as `mattpocock/cookout` in every
discipline it claims, and stronger where Elm's compiler gives something
TypeScript cannot. `docs/COMPARISON.md` is the scoreboard; a row without
evidence is Box 1.

Certified input: cookout @ `36f2f6ca` (2026-12-10), clean, 0 behind origin.

## Notes

- Skill: `writing-for-agents` for any doc; `wayfinder` for this map.
- The repo's thesis: claim → box. A row with no evidence is Box 1, labelled so.
- Elm wins: no `throw`, exhaustive `case`, opaque types, `Never`. Do not add
  TypeScript ceremony where the compiler already proves the thing.

## Decisions so far

- [Ratchet keyed on `<file> <rule>`, but zero findings stays the rule](docs/adr/0015-zero-findings-over-a-ratchet.md)
  — a baseline permits N; zero permits none. The ratchet's job is rule adoption.
  `NoPrematureLetComputation` adopted (0 findings); `NoMissingTypeAnnotationInLetIn`
  rejected (26 findings, all inference noise in `let` bindings).
- [The fast check runs what the change reaches](docs/adr/0016-change-scoped-check.md)
  — `npm run check`, 0.9s, fails closed, `RESULT:` verdict. Shares
  `doc-integrity.py` with `verify.sh` so the two cannot drift.
- [Budgets are defects, never failures](docs/adr/0017-budgets-are-defects.md) —
  always exits 0, because a target on time is an incentive to check less.
- [The commit hook runs the fast check](docs/adr/0018-commits-are-guarded.md) —
  plain `sh`, no dependency, `npm run hooks` installs it.
- [A compiler guarantee is pinned by a definition that stops building](docs/adr/0019-compiler-proven-guarantees.md)
  — `never : Shared.Msg -> String` only typechecks because `Shared.Msg` is `Never`.
- ADR numbers unique/gapless/indexed **and append-only** (check 17): a past ADR
  may gain a "Superseded in part on … by ADR NNNN" line, never lose one. Found by
  running my own edit against the check rather than by reading it.
- Every `ignoredDirectories` entry has a reason (check 18); every glossary `type`
  row carries an `Approved:` citation (check 15, direction 3).
- The lint baseline **file** cannot be raised either: `lint-ratchet.py` compares
  it against the version at `origin/main`. That hole was open until it was tried.

## Not yet specified

- **Coverage on changed lines — answered, and the answer is no.** `elm-coverage`
  0.4.1 was run against this tree: it instruments `src/`, then fails because its
  generated `.coverage/instrumented/app` directory does not exist, i.e. it does
  not understand this project's multi-source-directory layout (`src/` and
  `app/`). A coverage gate built on a tool that cannot run is a fake gate, which
  is worse than none. Revisit only when the tool supports the layout; until then
  the honest claim is "no coverage measurement".
- **A real browser.** Cookout runs Playwright. This skeleton has no HTTP server
  under test, so a browser suite would be testing elm-pages, not this code. The
  question to settle is: at what point does an app built on this skeleton earn
  one, and does the skeleton ship the config or the app?

## Out of scope

- Cookout's product surface (channels, inbox, CLI). Only its discipline is the
  reference.
- TypeScript/Effect idioms with no Elm analogue.
- Deploy/hosting. A skeleton is not a deployment.
