# 0011 — The shell is stateless and message-free

## Context

The elm-pages starter's `Shared.elm` has a model field, a `Msg`, an `update`
branch, and a layout that renders it. None of it is reachable: nothing sends the
message, and the layout cannot dispatch one. It compiles and lints clean, which
is what makes it dangerous: it advertises an extension point that does not
exist, and an agent reading the type will build against it.

## Decision

```elm
type alias Model = ()
type alias Msg = Never
```

`Never` is Elm's uninhabited type: no value of it can be constructed, so `update`
cannot be called and there is no branch to get wrong. `()` has no fields to
drift. Stateful UI is a slice in `src/Page/`.

`ErrorPage` uses the same trick: nothing on the page can be clicked, so
`type alias Msg = Never`.

## Consequences

- The shell cannot grow state without deleting `()` and `Never`, a diff no
  reviewer can miss.
- Shell state is Box 3 *for the shell* while the types are uninhabited; adding a
  field would demote the claim, which is why there is no second guard.
- `Factory.NoDeadMessage` reports any constructor added to `ErrorPage.Msg` that
  nothing produces, so the "extension point" cannot be reintroduced quietly.
