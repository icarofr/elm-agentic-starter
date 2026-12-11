# 0001 — One flat model and one flat message

## Context

Conventional Elm component architecture gives each page its own `Model` and
`Msg`, and the root wraps them:

```elm
type Msg
    = HomeMsg Home.Msg
    | AccountMsg Account.Msg
```

That wrapper is the only way to nest state in Elm, and it is what every
"scalable Elm architecture" writing recommends. It also means every message
crosses a boundary that must be decoded, re-wrapped, and handled exhaustively at
two levels.

An agent optimising for a green build takes the path of least resistance. Under
component architecture that path is "add a wrapper", and the cost compounds
silently: `update` becomes a dispatcher of dispatchers, and a message with no
handler is swallowed by the inner catch-all.

## Decision

One `Model` and one `Msg`, in one module, flat. A page is an *update slice*:

```elm
Page.Home.update : Msg -> Model -> ( Model, Cmd Msg )
```

The root `update` is a `case` over the single `Msg` type, delegating each
constructor to the slice that owns it.

Flatness is **Box 2**, not Box 3: `type Msg = Kid Page.Kid.Action` compiles.
`Factory.NoChildMessage` is what rejects it. Do not describe flatness as a
language guarantee.

## Consequences

- A new constructor with no handler is a compile error at exactly one `case`.
- No message crosses a module boundary, so nothing needs decoding or re-wrapping.
- A route cannot hold genuinely local UI state without widening the app model.
  That is the intended trade: one model is a constraint, not a slogan.
- The rule, not the compiler, holds the line. `Factory.NoChildMessage` is the
  guarantee; see [ADR 0010](0010-three-boxes.md).

## Rejected

- **Advice only.** Effect UI's post says nesting "is impossible to mess up under
  discipline". An agent has no discipline. A structural ban costs one rule.
- **Per-page state with root delegation.** Requires one wrapper constructor per
  page, which is the exact shape being banned.
