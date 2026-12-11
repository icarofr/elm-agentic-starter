# 0019 — Prove the Elm-only guarantees at the type level

## Context

Cookout is the reference for discipline, and its tooling is ahead of this repo's
in several ways that ADRs 0015–0018 have now closed. But cookout cannot express
one class of guarantee at all: its types are erased at runtime. A TypeScript
"opaque" type is a branded `string` that `as` erases; a `never` is a type-level
fiction a `throw` can defeat.

Elm erases nothing. `Never` is uninhabited, an unexposed constructor cannot be
called from outside its module, and a `case` over a custom type is
exhaustiveness-checked. Those are guarantees about *all executions*, not tests
that sample them.

This repo claimed several of them in prose — "the shell is stateless", "a domain
type cannot be forged" — and **nothing proved the claims at the type level**. The
shell could have been given a message tomorrow and no check would have noticed.

## Decision

Where a guarantee is the compiler's, it is **pinned by a definition that stops
compiling** if the guarantee is withdrawn:

- `tests/NeverTest.elm` annotates `Basics.never` at `Shared.Msg`. That only
  typechecks if `Shared.Msg` is `Never`. Giving the shell a constructable message
  breaks the build, so the claim is a compile-time fact rather than a test result.
- The domain types (`Money`, `Email`, `Order`) are opaque by construction (ADR
  0005), so forging one is a compile error in any module that does not own it.
  The existing `DomainTest` proves the *behaviour*; the opacity itself needs no
  test because it cannot be violated without editing the module.

Evasion row 25 in `scripts/self-test.sh` asserts the first: changing
`Shared.Msg` to `()` must fail the gate. It fails at check 7, `elm-pages build`,
because `tests/NeverTest.elm` is part of what the build typechecks — the
guarantee is caught by the same compiler pass that would have accepted the
change, before any test runs. That is the strongest available outcome: the
withdrawal of the guarantee does not survive to runtime at all.

## The comparison, stated honestly

Cookout is stronger than this repo at **verification breadth**: change-scoped
checks, coverage-on-changed, browser tests, stage budgets across a CI pipeline.
This repo is stronger at **guarantee strength per line**: the same claim costs a
test in TypeScript and a type in Elm.

Neither substitutes for the other, and the honest table (wayfinder map) says so:
breadth is a gap this repo closed with ADRs 0016–0018, and depth is an advantage
it did not previously have proof for. This ADR is that proof.

## Consequences

- A guarantee with no compile-time definition and no check is Box 1, and must be
  labelled so (ADR 0010). "The shell is stateless" is no longer Box 1: it has a
  definition that would fail to build.
- Do not write a runtime test for something the annotation already proves. A test
  that asserts what the compiler enforces is ceremony that reads as diligence.
- A new claim of the form "X cannot happen" must name where it would fail to
  compile, or it goes in the overwatch list as prose.
