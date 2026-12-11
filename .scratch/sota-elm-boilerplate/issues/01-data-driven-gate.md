# 01 — Make the gate data-driven: one registry, derived checks

Type: task
Status: resolved
Blocked by: —

## Question

`scripts/verify.sh` contains three **hand-maintained lists** that must agree with
each other and with the rule set:

1. `requiredRuleIds` in `ReviewConfig.elm` (a list).
2. The `expectations` map in check 3 (`path -> rule`).
3. The five `check_removal "Module" "file" "rule"` calls in check 4.

Finding 08 showed a rule registered in `config` with **no canary** passes the
gate. Finding 04 showed a deleted rule is caught only because the manifest names
it. The deeper problem is that the manifest and the canary list are both hand-
written, so "add a rule" has a correct spelling that nothing enforces.

**Resolve:** define a single source of truth for the rule set (the
`review/src/Factory/*.elm` modules, or a per-rule canary declaration), and derive
the manifest assertion, the canary-fire assertion, the false-positive assertion,
and the removal assertion from it — so a rule with no canary **fails**, and a
rule in `config` but not in the registry **fails**.

The design question inside this ticket: how a canary declares which rule it is the
canary for. Candidates: a `@canary For.Rule.Name` module-doc directive parsed by
the gate; a filename convention (`Violations/Nesting.elm` ↔ `Factory.NoChildMessage`
mapped by a single table); or a sidecar file. Pick one, state why.

## Answer

**One registry: `review/rule-registry.json`.** Checks 2–4 in `scripts/verify.sh`
are now derived from it, and both new holes were proven to fail.

Verified failures (each reproduced, then restored):
- A rule module `Factory.Orphan` created on disk but not registered →
  `FAIL Factory.Orphan exists in review/src/Factory but is NOT in rule-registry.json`.
- A registry entry with `canaries: []` →
  `FAIL Factory.NoChildMessage has NO canary — it cannot be shown to fire`.

Each entry is `{ id, module, canaries[], falsePositive[] }`. The gate derives:
1. **completeness** — every `review/src/Factory/*.elm` module (except `Types.elm`)
   appears in the registry, and every registry entry has a module on disk;
2. **registration** — every id is in `ReviewConfig.config` *and* in
   `requiredRuleIds`, plus the existing `elm-review --rules` probe that reads the
   compiled config;
3. **firing** — every named canary fires its own rule;
4. **false positives** — every named `falsePositive` file is clean of Factory
   reports;
5. **removal** — the loop is generated from the registry, so a rule cannot be
   added without a removal check.

Design decision inside this ticket (as the ticket asked): the **canary does not
declare** which rule it belongs to; the **registry does**. A `@canary` module
directive would require parsing Elm doc comments with regex and would fail open
when malformed. A JSON registry is machine-checked in both directions — a
missing module fails, a missing canary fails — which a comment cannot give you.

Adding a rule is now one correct spelling: write the module, add a canary, add
one registry entry. Forgetting any step fails the gate. The three-list
synchronisation problem that made finding 08 possible is structurally gone.
