# 0003 — One effect representation

## Context

The elm-pages starter returns `Effect msg` from a page's `update`, where `Effect`
is the framework's type. Elm's own effect type is `Cmd msg`. Having both in a
program means every handler must decide which one an effect is, and the two drift
apart: a slice returns a `Cmd`, the route needs an `Effect`, and somewhere a
conversion is guessed wrong.

## Decision

`Cmd Msg` everywhere in `src/`. The framework's `Effect` appears only in
`app/Effect.elm`, which is a boundary adapter and nothing else. It exposes
exactly one way in (`Effect.fromCmd`), one map, one batch, and the `perform` field
the framework requires.

`Factory.NoEffectInSlices` rejects any module outside `app/` that imports the
adapter.

## Consequences

- One representation of "something happens later", so there is no conversion to
  get wrong.
- A rendering function cannot construct and return a live effect; see
  `Factory.NoRenderEffect`.
- The adapter exists because the framework's signatures force it, not because
  the app wants it. It has no `fromFetcher`, no `fromTask`, no second
  constructor: one representation, one bridge.
