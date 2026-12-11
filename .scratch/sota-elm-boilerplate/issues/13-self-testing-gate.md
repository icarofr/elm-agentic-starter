# 13 — Make the gate's failure evidence a program

Type: task
Status: resolved
Blocked by: 12

## Question

`README.md` claimed "a gate that has been shown to fail" and proved it with a
**pasted transcript** of `FAIL` lines. Is that evidence, or is it the exact
artifact this repo exists to discredit?

## Answer

It was the artifact. A pasted transcript is a Box 1 claim — "these evasions are
caught" — wearing a Box 2 costume. It cannot go stale loudly: the transcript keeps
looking right after the check it describes is weakened, and nobody re-runs it.

So the transcript became a program: **`scripts/self-test.sh`**, `npm run self-test`.

### How it works

A table of 13 `name | mutation | expected-failure-substring` rows. Each row is
applied to a **throwaway copy** of the tree (with `node_modules`, `elm-stuff` and
`dist` symlink-shared so a row costs seconds, not minutes), then `verify.sh` runs
against the copy and two assertions are made:

1. `verify.sh` fails.
2. The failure output names the check / rule we expected.

Assertion 2 is what makes it honest. Without it, a typo in a mutation would
produce a broken tree that "passes" the harness — the proxy failure mode from
`findings/01` and `02`, reproduced in the test harness itself.

### The rows

| Evasion | Asserted to be caught by |
| --- | --- |
| `Attr.style` in a page | `Factory.NoRawStyle` |
| `Attr.attribute "style" "…"` | `Factory.NoRawStyle` |
| `Element.htmlAttribute (Attr.style …)` | `Factory.NoRawStyle` |
| a `.css` file in the tree | check 11 |
| a `Msg` carrying a foreign custom type | `Factory.NoChildMessage` |
| a route declaring its own `Msg`/`Model` | `Factory.NoRouteState` |
| `Domain.Email` exposing `Email(..)` | `Factory.OpaqueDomain` |
| `Attr.src "/images/…"` | `Factory.NoRawAssetPath` |
| a rule deleted from `rule-registry.json` | check 2 |
| a rule removed from `ReviewConfig` | check 4 |
| a canary deleted | check 2 |
| `src/Page` added to `ignoredDirectories` | check 5 |
| an API route that writes no body | check 8 |

### Wiring

- `npm run self-test`
- CI job `self-test` (needs `verify`, separate job so a broken row is obviously
  distinct from a broken build).
- `scripts/lint-config-guard.sh` now counts `^run_one \` rows and fails a PR that
  deletes one without `Lint-approved-by:`. Deleting a row is deleting a claim.

### Two real bugs the harness found, in the guard itself

Writing the harness and then *testing the guard's new arms* exposed two dead
checks in `scripts/lint-config-guard.sh`, both of which had been reporting OK
while looking at nothing:

1. **`count()` had no `re.MULTILINE`.** Every anchored pattern (`^run_one`,
   `^note "N.`) matched zero on both sides, so the new arms compared `0` to `0`.
   The old `\bRule\b` count was unaffected only because it was unanchored.
2. **`\bRule\b` was a dead proxy.** It matched the import alias and the type
   annotation, never an entry in `config`, so deleting `, Factory.NoDeadMessage.rule`
   left the count unchanged. Replaced with `\.rule\b`.

A third, also fixed: `ignoreErrorsForDirectories` was counted as a *call*, which
appears once regardless of how many directories are listed. It now counts entries
in the list body.

All three are the same lesson as finding 08: **a check that is not itself checked
is Box 1 documentation.** The harness is what caught them, which is the point of
the ticket.
