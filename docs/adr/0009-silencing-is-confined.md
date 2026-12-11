# 0009 — Silencing is confined to generated output

## Context

`ignoredDirectories` in a review config turns every rule off for a directory.
Adding `"src/Page"` used to silence the entire application with the gate green —
the canaries live at `canary/src/...`, outside the root review runs from, so they
could not catch it.

Guarding only that one binding leaves three equivalent one-liners open: an inline
`Rule.ignoreErrorsForDirectories [ "src/Page" ]`, a second additive
`.ignoreErrorsForDirectories` call, and `Rule.ignoreErrorsForFiles`.

## Decision

Check 5 refuses:

- any `ignoredDirectories` entry inside a `source-directories` path, unless it is
  named in `generatedOutput`,
- `Rule.ignoreErrorsForFiles` outright,
- `ignoreErrorsForDirectories` more than once,
- a source directory named as a string literal anywhere else in the config.

Silencing is therefore expressible only through the one declared binding.

## Consequences

- Application code cannot be silenced at all.
- Adding a genuinely generated directory is a visible diff in `generatedOutput`,
  the one file a reviewer reads to answer "what is exempt?".
- This is checkable because silencing is a *syntax* fact about one file.
  Reading the compiled rule set, which would be the general solution, is not
  something elm-review exposes.
