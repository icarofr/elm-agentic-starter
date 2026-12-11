# 0014 — Comments record nothing; decisions go to ADRs

## Context

The repo accumulated 1601 comment lines across 5714 lines of Elm (28%). A census
found four kinds:

- **Tautology** — restates what the code already says (`-- Increment the count`).
- **Excuse** — explains why a rough edge is acceptable, which lets the rough edge
  survive (`-- This is a bit hacky but it works`). The comment is what stops it
  being fixed.
- **Stale** — describes a version of the code that no longer exists.
- **Decision Record** — a non-obvious choice that a future reader cannot
  reconstruct from the code, such as a rejected alternative.

Only the last earns its token cost. The rest actively mislead: a stale comment is
worse than no comment, and an excuse is a reason not to improve the code.

The essays also had a cost beyond length. They sat in `{-| -}` blocks, so
`elm-review` could not reason about them, nothing kept them true, and a session
re-reading `GUARANTEES.md` five times was reading the same essays again.

## Decision

**Comments record nothing that the code, an ADR, or a doc already says.** A
decision goes to `docs/adr/`, one file per decision, where it can be reviewed
once and linked from many places.

Four categories, four actions:

| Category | Test | Action |
| --- | --- | --- |
| Tautology | Deleting it loses no information | Delete |
| Excuse | It explains why code is rough | Delete, and fix or file the rough edge |
| Stale | It describes code that is gone | Delete |
| Decision Record | A reader could not reconstruct it | Move to an ADR, then delete |

Permitted without an ADR: the `@docs` list Elm requires to expose a module's
values, and nothing else. A *trap* — a compiler or framework behaviour that will
bite the next reader — is a decision record: it goes in the ADR that governs the
area, where a reader looks before changing it. There is no inline trap comment,
because "this one line is allowed" is the exception that becomes a category.

Enforcement is `Factory.NoComment`, ratcheted. Its `allowlist` binding in
`review/src/Factory/NoComment.elm` is the single source of truth: it lists every
file that still has a comment. A comment in a file not on the list fails check 1.
Deleting a comment and leaving the file listed fails check 13, so the list cannot
drift ahead of reality. There is deliberately no second copy in JSON: a JSON file
and an Elm list that must agree is the drift this repo exists to prevent, and a
check that reads the JSON would pass while the rule read the Elm.

The ratchet is **empty** — every comment in the tree is gone — and the rule stays
on so the next one fails. That is what makes this a ban rather than a clean-up.

## Consequences

- The code says what it does; the ADRs say why. A reader follows one pointer.
- A comment that would have been an essay becomes a link: `see ADR 0006`.
- The ratchet means the migration never blocks work: a file moves off the list
  when its comments are dealt with, and the list only shrinks.
- The rule is Box 2. Elm has no way to forbid a comment.
- Deleting comments never changes behaviour: the gate, the canaries and the
  tests are all still green afterwards, which is the check that the deletion was
  information-free.
