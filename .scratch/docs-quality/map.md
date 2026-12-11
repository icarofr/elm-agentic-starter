# Map — agent-consumable docs and comments

Label: wayfinder:map
Status: complete

## Destination

A repo where an agent needs the minimum possible reading to act correctly:
every code comment either earns its place by recording a non-obvious decision
(moved to an ADR) or is deleted; ADRs hold decisions, not history; the comment
ban is enforced with a ratchet; and the `AGENTS.md` → docs pointers are sharp
enough that sessions stop re-reading large files. Verified by a green gate.

## Notes

- Skill: `writing-for-agents` (context pointers, information hierarchy,
  progressive disclosure, leading words, pruning, no-ops, negation).
- Skill: `retro` (navigation, automated checks, coding standards, tool economy).
- Skill: `wayfinder` (this map's structure).
- The repo's own thesis: a claim without a box is a claim you are trusting. Any
  new doc claim should be machine-checked where cheap.
- Box model: 1 = prose, 2 = codebase check, 3 = compiler. Docs about the Box 2
  checks must never imply Box 3.

## Decisions so far

- [Census: what actually exists and how big it is](tickets/census.md) — 1601
  Elm comment lines across 5714 (28%); 3 docs; one `DECISIONS.md` of 13 entries
  written as narrative history; scripts are 5–31% comments.
- [Nav signal from the last 10 sessions](tickets/nav-signal.md) — 83% of 25k
  shell commands are navigation; `verify.sh` re-read 15×, `README.md` 9×,
  `GUARANTEES.md` 5× in single sessions; no failures, so the cost is re-reading
  and re-orienting, not trial and error.
- [Comment taxonomy and the ratchet design](tickets/comment-policy.md) — ADRs
  replace comment essays; the ban is ratcheted by an explicit allowlist parsed
  by an elm-review rule, because elm-review cannot cheaply see file paths in a
  module rule and an allowlist diff is more reviewable than a path check.
- [ADR shape: decisions, not a trace](tickets/adr-shape.md) — one ADR per
  decision, Nygard-style (context/decision/consequences), replacing the
  narrative `DC*` history. The `DC*` numbering fragments the Box guarantee IDs
  and buries the live decision under rejected alternatives.
- [Doc surface: one entry point, disclosed by branch](tickets/doc-surface.md) —
  `AGENTS.md` is the router; `CONVENTIONS.md` and `GUARANTEES.md` stay as
  reference behind pointers; `README.md` stops duplicating them; the 900-line
  `verify.sh` gets a per-check doc so agents stop reading it whole.

## Outcome

- **Comments:** 1601 → 0 non-`@docs` comment lines. 1,474 Elm lines deleted
  (5,714 → 4,328, −24%). Gate green before and after, which is the proof the
  deletions were information-free.
- **Docs:** 618 lines removed from docs, 1,699 added across 14 ADRs + `GATE.md`
  + `RETRO.md`. Net docs are *larger* but each file is scoped to one question and
  reached by a pointer, instead of three files restating each other.
- **Enforcement:** `Factory.NoComment` + ratchet (check 13, both directions) +
  two self-test rows (17 total). `docs/GATE.md` + check 14 so doc pointers cannot
  rot.
- **Shed estimate, computed from git:** `git diff --shortstat` — 43 insertions,
  1,474 deletions across 56 Elm files.

## Not yet specified

(none)

## Out of scope

- Rewriting the rules' *behaviour*. This effort changes what is said about the
  rules, not what they do, except for the new comment rule.
- Documentation of other projects (`pohjola`, `vog`, `nohar`).
- The `link` URL-enforcement gap: the comment that excused it was deleted and the
  gap is filed as `.scratch/docs-quality/issues/15-navigation-urls.md`. Building
  the rule is a separate effort with its own canary.
