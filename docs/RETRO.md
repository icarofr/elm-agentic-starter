# Retro: navigating this repo

Read from the last ten agent sessions in this project. The question was where an
agent spends tokens before it can act, not what it produced.

## What the sessions show

- **25,046 shell commands across ten sessions; 20,805 (83%) were navigation** —
  `cat`, `head`, `rg`, `find`, `ls`. The work is overwhelmingly *finding* rather
  than *changing*.
- **The same large files are re-read inside a single session**: `scripts/verify.janet`
  15 times, `README.md` 9 times, `docs/GUARANTEES.md` 5 times. Each read is a full
  file, because there was no smaller view of it.
- **Zero of the failed commands were about the repo's architecture.** The
  failures were build-environment issues. So the cost is not trial and error; it
  is re-orientation.
- Doc references in the sessions include READMEs, setup guides and FAQ files that
  are **not in this tree**. Those came from other projects in
  the same workspace, not this tree; no agent guessed at a missing doc *here*.

The signal is a repo that is easy to be *in* and slow to *read*: one huge script,
three large docs that restate each other, and terse pointers.

## What changed, in order of severity

1. **`scripts/verify.janet` is 900+ lines and has no smaller view.** Agents read it
   whole to answer "what does check 5 do?". Fixed with `docs/GATE.md`: one row per
   check and the failure it prevents. The script keeps the implementation; the doc
   carries the map. Check 14 now fails if a doc pointer breaks, so the map cannot
   rot away from the tree.

2. **`README.md` restated `GUARANTEES.md` and `CONVENTIONS.md`.** Three copies of
   the "three boxes" section, each with a slightly different list. An agent that
   reads all three has to reconcile them. Fixed by making `README.md` orientation
   only: it says which doc to read for which decision, and nothing else. The
   reasoning lives in one place per topic.

3. **`AGENTS.md` was 145 lines of argument.** It explained *why* each check exists,
   which is the same content as `CONVENTIONS.md` and `GUARANTEES.md`, and it was
   the one file loaded on every turn. Fixed: `AGENTS.md` is now a router — a table
   of decision → document, the anti-pattern list, and the one rule that matters
   (never weaken a check to go green). The argument moved to where it is read on
   demand.

4. **A `DECISIONS.md` was 175 lines of narrative history** numbered `DC1`–`DC13`
   with rejected alternatives interleaved into the decision. An agent looking for
   "why is the shell stateless" read the whole file. Fixed: `docs/adr/`, one file
   per decision, each with Context / Decision / Consequences / Rejected, plus an
   index table that says *when* to read each one.

5. **1601 comment lines (28% of the Elm tree) carried decisions in a place nothing
   checks.** Removed: every decision moved to an ADR first, then the comment was
   deleted. 1,474 Elm lines deleted, gate green, which is the proof the deletions
   were information-free. `Factory.NoComment` plus its ratchet stops the sediment
   returning.

## What this leaves

- One entry point (`AGENTS.md`), one map of the gate (`docs/GATE.md`), one place
  per decision (`docs/adr/`), and one procedure for the comment ban
  (`.claude/skills/delete-comment`).
- Three checks exist so navigation cannot rot: check 14 (doc pointers resolve),
  check 12 (the recipe matches the tree), check 13 (the comment ratchet matches
  reality).

## What was *not* changed, and why

- **`CONVENTIONS.md` and `GUARANTEES.md` are still long.** They are reference, read
  on demand behind a pointer, which is where reference belongs. Splitting them
  further would spend a pointer per rule to save nothing: an agent looking up one
  rule reads one section, not the file.
- **The scripts still carry comments.** Shell comments explain non-obvious
  sequencing (`check 0` before `check 1`), and the taxonomy in ADR 0014 is about
  *Elm* comments, where the code can express the same information in a type. A
  shell script cannot: `set -euo pipefail` says nothing about why a subshell is
  needed. Left alone deliberately, and the ratchet is scoped to `.elm`.
