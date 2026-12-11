# 0013 — Rules resolve names, never match text

## Context

A rule that matches the string `"Http"` passes `import Http as H`. A rule that
looks for a return type literally named `Html` misses a record wrapping it. A
rule that checks the rightmost constructor misses `( Int, Cmd Msg )`.

Every one of these was a real bug in this repo's rules, found by canaries.

## Decision

Three requirements for every rule:

1. **Resolve, don't match text.** Ask `ModuleNameLookupTable.moduleNameFor` which
   module a name resolves to.
2. **Ask structurally.** "Does this type contain X" descends into records, tuples,
   and type arguments.
3. **Add a canary and an allowed case.** A rule with only a failing test can
   still be over-broad, and an over-broad rule gets suppressed — at which point it
   protects nothing.

## Consequences

- Every rule's canary is mandatory and registered in `review/rule-registry.json`;
  a rule with no canary cannot be registered.
- The `Allowed.elm` canaries are load-bearing, not decoration: they are the
  false-positive tests that keep a rule from being turned off.
- A known limitation is recorded as a tested fact (`Violations/DeadButSent.elm`),
  not as prose, so the gate fails if the rule starts firing on it.
