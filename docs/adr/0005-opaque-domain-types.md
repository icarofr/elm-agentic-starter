# 0005 — Opaque domain types

## Context

An email address and a money amount are both "a `String`" and "a `Float`" until
someone parses them. Validated-email-by-convention fails the moment a function
takes a raw `String` and someone passes an unvalidated one. `Float` money fails
the moment someone adds `0.1` and `0.2`.

## Decision

`src/Domain/Email.elm` and `src/Domain/Money.elm` expose their types **without
constructors**, and expose one smart constructor:

```elm
Email.fromString : String -> Result String Email
Money.fromCents : Int -> Money
```

`Money` is stored as integer cents. Nothing in the program can construct an
`Email` or a forged `Money` except through those functions.

This is **Box 3** for as long as the constructor stays unexposed: the compiler
enforces it. The moment `Email(..)` appears in an `exposing` list it becomes
Box 1, which is why `Factory.OpaqueDomain` exists as a Box 2 backstop.

## Consequences

- A function that needs a valid email takes `Email`, so validation cannot be
  skipped by passing a string.
- A record crossing the wire decodes into `Money` at the boundary
  (`Domain.Order.decoder`), so the integer-cents invariant holds through the
  app, not just at the edges.
- Raw `String` still reaches the domain layer at the parse point. The boundary is
  named (`fromString`) rather than implicit.
- See [ADR 0010](0010-three-boxes.md) for why the box changes when the
  constructor is exposed.
