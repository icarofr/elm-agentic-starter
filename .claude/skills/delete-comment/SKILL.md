---
name: delete-comment
description: Delete comments from an Elm repo and ratchet the ban. Use when a file or area is full of comments that restate the code, explain a hack, or describe code that no longer exists, and the information should move into ADRs.
---

# Delete comments

This repo keeps no explanatory comments (ADR
[0014](../../../docs/adr/0014-comments-are-adrs.md)). A decision lives in
`docs/adr/`. Run this when a file, a directory, or a whole repo still carries
comments — including the first migration, and including any file an agent
reintroduced comments into.

The work is **judgement, then deletion**, in that order: a comment is deleted
only after you have decided its information is either already in the code, wrong,
or moved to an ADR.

## Steps

### 1. Census

Run the counter. It lists every file with a comment and the line count.

    janet scripts/strip-comments.janet --check $(find src app tests review/src -name '*.elm')

**Done when** you have the total comment-line count and the per-file breakdown.

### 2. Classify every block

Read each comment block and assign exactly one category:

| Category | Test | Action |
| --- | --- | --- |
| Tautology | Deleting it loses nothing a reader could not see in the code. | Delete. |
| Excuse | It explains why the code is rough, or why a shortcut is acceptable. | Delete, and fix the code or file an issue. An excuse is why the rough edge survives. |
| Stale | It describes a version of the code that is gone. | Delete. |
| Decision record | A reader could not reconstruct *why* from the code, and it is a real choice with a rejected alternative. | Move to an ADR, then delete. |

One thing is not a comment for this purpose, and is left alone: the `@docs` line
Elm requires to expose a module's values. Everything else goes, including a "trap"
(a surprising framework behaviour): a trap is a decision record, and it belongs in
the ADR that governs that area.

**Done when** every block has a category, and every `Decision record` block has a
target ADR (existing, or one you are about to write).

### 3. Extract the decision records first

Write or amend the ADR before deleting the comment. If you delete first and get
distracted, the decision is gone and its justification with it.

An ADR has: **Context** (what makes this non-obvious), **Decision** (what was
chosen), **Consequences** (including the costs), and optionally **Rejected**.

**Done when** each extracted decision is readable in `docs/adr/` without the
comment it came from.

### 4. Delete

    janet scripts/strip-comments.janet $(find src app tests review/src -name '*.elm')

Then format and type-check:

    npm run format && npm run verify

Fix the handful of trailing comments the stripper leaves (a `--` inside a list
literal) by hand — they are exactly the ones a naive strip cannot safely remove.

**Done when** `npm run verify` is green. That is the proof the deletion was
information-free: nothing changed but comments, so nothing may break.

### 5. Ratchet the allowlist

The `allowlist` binding in `review/src/Factory/NoComment.elm` lists every file that still has a comment. The
rule (`Factory.NoComment`) rejects a comment in a file not on the list, and check
13 of the gate rejects an entry for a file that has no comments left.

After a file's comments are gone, remove it from the list. Do this in the same
commit as the deletion, so the ratchet never claims more than the truth.

    npm run verify   # check 13 fails if the list and reality disagree

**Done when** check 13 passes and the list only shrank.

### 6. Report the shed

    git diff --shortstat HEAD~1 -- '*.elm'

**Done when** you can state, from git rather than an estimate, how many lines
went and what fraction of the tree that was.

## Adding the rule to a new repo

1. Copy `review/src/Factory/NoComment.elm` into the new project's review config.
2. Start the rule's `allowlist` with **every** file that currently has a
   comment, so the gate is green on day one and the list only shrinks.
3. Register the rule in `rule-registry.json`, `ReviewConfig.requiredRuleIds`, and
   `config`, plus a canary. The gate's checks 2–4 then prove it fires and that
   removing it silences its canary.
4. Copy the check-13 block from `scripts/verify.janet` — without it the list rots
   into a record of work never done.
