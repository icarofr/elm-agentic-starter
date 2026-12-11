# 0010 — Three boxes; no guarantee without a box

## Context

"Flatness is unspellable" was written as a language guarantee. It is spellable:
`type Msg = Kid Page.Kid.Action` compiles. Labelling it Box 3 made an agent stop
verifying at the exact point where verification was the only thing holding the
line.

Every overclaim in this repo has had that shape: a claim about a convention,
written in the grammar of a guarantee.

## Decision

Every guarantee names its box:

- **Box 3** — holds for *every* Elm program. The compiler enforces it. The list
  is short on purpose.
- **Box 2** — checked by this repo. The check is itself checked: it fires on a
  canary, and removing the rule silences that canary specifically.
- **Box 1** — prose, convention, or review. **Not enforced.** Listed so an agent
  knows what it cannot rely on.

A guarantee without a box is a guarantee you are trusting, and must not be
written.

## Consequences

- The box belongs to the *arrangement*, not the type name: `Email` is Box 3 while
  its constructor is unexposed, and Box 1 the moment `Email(..)` is exported.
- A Box 2 claim must name the machinery that proves it, or it is Box 1.
- Reviewing a claim is mechanical: find the box, find the evidence.
