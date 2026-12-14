# review/

Custom architecture rules. These are the machine-checked half of the conventions
in `../CONVENTIONS.md`.

## Why these exist

Every rule here was written because the naive version was bypassed by ordinary,
well-written code. The findings are in the notes repo:

| Rule | Naive version failed because |
| --- | --- |
| `Factory.NoRenderEffect` | `viewTypes = ["Html","Svg"]` could not see elm-ui's `Element`, nor a record-wrapped `View`. |
| `Factory.NoChildMessage` | nothing enforced flatness; elm-taco could only recommend it. `Ms`-suffix matching missed `Action`. |
| `Factory.NoRawStyle` | nothing stopped `style "margin: 13px"` from spreading. |
| `Factory.MessageNaming` | `Got*`/`Noop` are the signature of nesting and indirection. `startsWith "Update"` also flagged `UpdatedSearch`. |
| `Factory.NoDeadMessage` | `NoUnused` counts a constructor matched in a `case` as used, even when nothing sends it. |

## The three rules for writing a rule here

1. **Resolve, do not match text.** Use `ModuleNameLookupTable.moduleNameFor`.
   A textual match on `["Http"]` passes `import Http as H`.
2. **Ask structurally.** "Does this type contain a rendered type" uses
   `Factory.Types.containsAny`, which descends into records, tuples, and type
   arguments. Checking the rightmost constructor is how `(Int, Cmd Msg)` got
   through.
3. **Add a canary, and an allowed case.** A rule with only a failing test can
   still be over-broad, and an over-broad rule gets suppressed. Add the violating
   shape under `canary/src/Violations/` and a legitimate neighbour to
   `canary/src/Allowed.elm`.

`scripts/verify.janet` does three things with these files: it requires each
`Violations/` file to trip its own rule, requires `Allowed.elm` to report zero
factory errors, and removes each rule in turn to prove it is the thing catching
its violation.

`rendered-types.json` lives here too, and it is not documentation: check 5
requires every direct dependency in `elm.json` to be triaged there.
