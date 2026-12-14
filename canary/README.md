# canary/

**Do not fix these files.** They are deliberately wrong.

`scripts/verify.janet` runs `elm-review` here and fails unless:

1. every rule in `review/src/ReviewConfig.elm`'s `requiredRuleIds` reports at
   least one error on its own file under `src/Violations/`, and
2. **`src/Allowed.elm` reports no factory errors at all.**

The second half matters as much as the first. A rule that flags everything
passes a "does it fire" test while being useless. `Allowed.elm` is the
false-positive canary: it contains every legitimate shape the rules must permit,
including a locally-declared message type, plain-data payloads, and a view that
returns a record of `Html`.

`src/AllowKid.elm` is not itself a violation file. It exists so that
`Violations/Renamed.elm` has a real child component to carry whose message type
is named `Action` rather than `Msg` — the rename evasion the first version of
`Factory.NoChildMessage` walked straight through.

`Violations/Dead.elm` covers the rule that no upstream convention numbered:
`Factory.NoDeadMessage`, which requires every `Msg` constructor to be *produced*,
not merely matched.
