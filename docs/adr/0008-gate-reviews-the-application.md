# 0008 — The gate reviews the application, not only the canaries

## Context

Earlier versions of the gate ran `elm-review` only inside `canary/`. That proves
the rules *fire* on deliberately-bad files. It proves nothing about the product.

The difference was not academic: a raw `Html.Attributes.style` in
`src/Page/Account.elm` compiled, formatted clean, and `verify` exited 0.

A second hole: taking the verdict from the process exit code. `elm-review
suppress` writes suppression files and then exits 0 while the findings still
exist, so an exit-code check prints PASS on a suppressed tree.

## Decision

Check 1 runs `elm-review --config review` over `src/` and `app/` and requires
zero findings, reading the verdict from `--report json`, never the exit code.
The JSON report does not honour suppressions.

Check 0 runs `elm-pages gen` first, because `.elm-pages/` is gitignored and is the
only tree that imports `app/Route/**`. Without it, `NoUnused` reports the whole of
`app/` as unused on a fresh clone and the gate fails falsely.

## Consequences

- A violation written into the product fails the gate, which is the claim the
  repo makes.
- The verdict is a property of the code, not of whether someone suppressed it.
- A clean clone produces the same verdict as a warm working copy. A check whose
  result depends on build leftovers is not a check.
