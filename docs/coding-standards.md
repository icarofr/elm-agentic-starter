# Coding standards

The judgement calls no check makes. `CONVENTIONS.md` says what the boxes are;
this says how to write code so the boxes stay true and a reader can follow you.

Read this before writing code. Nothing here is enforced by `scripts/verify.janet`,
which is exactly why it is written down: a check that could enforce it would
already be in the gate.

## 1. Name the domain term before the identifier

`GLOSSARY.md` holds the vocabulary. If the thing you are about to write has a name
there, use that word. If it does not have one yet, add it first.

The failure this prevents: `data`, `payload`, `info`, `item`, `obj` — five words
for one concept, each hidden behind a `String` because nobody agreed what the
concept was. An opaque type (ADR 0005) is only worth having if it is named.

## 2. A function does one thing, and its name says which

`updateOrder` should not also resend the welcome email. When a name has an "and"
in it, split it. Elm makes this cheap: a helper is a top-level function, not a
class, and the compiler tells you when it is unused.

Prefer a pipeline over a nested `let`:

```elm
result =
    raw
        |> String.trim
        |> String.toLower
        |> Domain.Email.fromString
```

Over:

```elm
result =
    let
        trimmed =
            String.trim raw

        lowered =
            String.toLower trimmed
    in
    Domain.Email.fromString lowered
```

Both are correct. The pipeline is shorter, has no names to invent, and cannot be
misread as steps that must happen in two places.

## 3. `case` exhaustively, and let a total function be total

Never write a `_ ->` arm in a `case` over a domain type. The wildcard is how a new
constructor silently inherits old behaviour. If the compiler says the `case` is
non-exhaustive after you add a constructor, that error is the feature.

A function that can fail returns `Maybe` or `Result`, never a sentinel. There is
no `null`, no `-1`, no `""` meaning absent: `Domain.Email.fromString` returns
`Maybe Email` and the type is the only way through.

## 4. Failures are values, not exceptions

There is no `throw` and no `try`. A failure that a caller must handle is a
`Result`; a failure the caller may ignore is a `Maybe`. The compiler's
exhaustiveness check does the work a `catch` would do, except it cannot be
forgotten.

`Debug.todo` and `Debug.log` are rejected by `NoDebug.TodoOrToString` and
`NoDebug.Log`. Do not reach for `Debug.todo` to make the compiler quiet: it
converts a compile error into a runtime crash, which is strictly worse.

## 5. Effects belong to `update`, and requests are named

A `Cmd` is produced by `Update.update` and dispatched to a slice. The slice calls
a function in `Requests.elm` and returns its `Cmd`. A view returns `Html msg`
and nothing else, including transitively (ADR 0003).

Name a request after what it asks for, not what it does to the model:
`fetchOrder`, not `loadOrderIntoModel`. The model change belongs to the message
that comes back.

## 6. Messages are facts about what happened

`OrderClicked`, `EmailChanged`, `OrderLoaded`. Not `SetLoading`, not
`UpdateModel`, not `DoFetch`. A message that names a mutation is a command in
disguise, and it makes the update function a list of assignments rather than a
description of how the model responds to events.

`Factory.MessageNaming` covers the mechanical half. The other half is judgement:
if you cannot say what *happened* to produce this message, the message is wrong.

## 7. State is a type, not three booleans

`RemoteData e a` is `NotAsked | Loading | Failure e | Success a`. Do not write
`{ loading : Bool, error : Maybe String, data : Maybe a }`: it admits eight states
of which four are nonsense (`loading = True, data = Just x`) and every consumer
must decide what each means.

The same rule for any set of flags that cannot all be true at once: make the
impossible state unrepresentable with a custom type, and let `case` handle the
rest.

## 8. Parse at the boundary, trust inside

Decode once, at the edge, into a domain type (ADR 0005). Inside the app, a
`Domain.Email` is a valid email because the only way to obtain one is
`fromString`, which returns `Maybe`. Never re-validate; never `fromString` a value
that is already a `Email` (it should not typecheck, and if it does, the type is
not opaque and the ADR is not being followed).

## 9. Style with tokens, never with literals

Colour, spacing and radii come from `Design.Tokens`, which reads them from the
generated `Theme` module over `app/style.css`'s `@theme` block. A literal `"13px"`
or a `Tw.raw "mt-[13px]"` is a value with no name: it cannot be changed everywhere
and cannot be reviewed.

Write classes as list literals of typed values — `classes [ Tw.p Theme.s4 ]`. A
`List.map`, a parameter, or a spliced list all compile and extract to nothing, so
they fail `Factory.ClassesAreLiteral` (ADR 0024).

If a value is missing from the tokens, add it: a token is a name for a decision,
and the decision deserves to be visible. If a *class* is missing from the
generated API, add a named `Tw.raw` token in `Design.Tokens` — check 11c allows
two, and lives in one file so the escape is auditable.

## 10. Delete, do not comment out

There is no version control archaeology in the file: git has it. A commented-out
block is a decision nobody made, and `Factory.NoComment` (ADR 0014) will reject
it. If you need to remember why something is not done, record it in an ADR.

## 11. A doc pointer is a promise

When a doc names `scripts/verify.janet`, the file must exist and the check must be
there. Checks 13–15 fail on a broken pointer because a renamed file costs an agent
a full exploration loop, after which it distrusts the whole document. If you move
a file, move the pointer in the same change.

## 12. Small files, obvious module names

A module with one clear job is easier to navigate than a large one with sections.
When a module passes ~300 lines, look for the seam. `src/` is organised by what
the thing *is* (`Domain`, `Page`, `Design`, `Route`), not by what layer it is in:
there is no `utils`, no `helpers`, no `common`. A module named `Utils` is a module
whose job nobody could name, which is the same failure as §1.
