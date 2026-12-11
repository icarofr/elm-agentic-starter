# 0004 — Four-state remote data

## Context

The common modelling for a request is `Maybe a` plus `isLoading : Bool`. That
admits "loading and also holding a value", "failed and also holding a value", and
"never asked but not loading" — states every view interprets differently, and
each view is a place an agent can disagree with the last one.

## Decision

One type, four states:

```elm
type RemoteData error value
    = NotAsked
    | Loading
    | Failure error
    | Success value
```

No `Refreshing`. Stale-while-revalidate is a policy (keep the last `Success`
alongside), not a fifth case every view must handle. A state nobody uses is how
types grow branches an agent then has to satisfy.

## Consequences

- A view over a `RemoteData` has four branches and no "is it loading *and* do we
  have stale data" question to answer, because that state is unrepresentable.
- Adding a case is a compile error in every view, which is the point: the
  compiler enumerates the places that must decide.
- **Verified by removal:** an unused `LoadingReason` type was added, reported by
  `NoUnused.Exports`, and deleted. The gate caught speculative state.
