# 05 — Close the route-module hole (A4 is Box 1)

Type: task
Status: resolved
Blocked by: —

## Question

A4 says the route aliases the app's `Model`/`Msg`. `GUARANTEES.md` is honest that
this is **Box 1**: nothing rejects a route module that declares
`type Msg = HomeMsg` and grows its own `update`. `NoChildMessage` inspects message
*payloads*, and a route-local `Msg` is not a payload — so the one boundary the
architecture depends on is the one thing unenforced.

**Resolve:** add a rule (or extend `NoChildMessage`) that rejects, in
`app/Route/**` and `app/Shared.elm`:
- a `type` declaration named `Msg`, `Model`, or ending in `Msg` that is not a
  `type alias` of the app's, and
- a route-local `update` whose body is not a delegation (harder; may be out of
  reach — if so, state it and leave A4 Box 1 rather than claiming otherwise).

The first half is a small, high-value AST rule and moves A4 from Box 1 to Box 2
for the *type* half. The second half is a review signal unless a structural test
can be found.

Deliverable: rule + canary (`canary/src/Violations/RouteMsg.elm`) + a false-
positive case + `verify.sh` registration via ticket 01's registry.

## Answer

**The type half of A4 is now Box 2. The `update`-is-a-delegation half stays
Box 1, stated honestly.**

New rule `Factory.NoRouteState` rejects, in `app/Route/**` and `app/Shared.elm`,
any **custom type** named `Msg`, `Model`, or ending in `Msg`. A **`type alias`**
is allowed — an alias adds no constructors, so it cannot become a state machine.

Verified:
- `canary/src/Route/Bad.elm` (`type Msg = ClickedRouteThing | …`, `type Model =
  RouteModel …`) → `PASS Factory.NoRouteState fires on src/Route/Bad.elm`.
- `canary/src/Route/Good.elm` (`type alias Msg = ()`, `type alias Model = …`) →
  `PASS … is clean of factory errors`. This is the false-positive guard: rejecting
  the alias spelling would push agents *toward* declaring route-local types.
- Removing the rule silences its own canary: `PASS removing
  Factory.NoRouteState silences Factory.NoRouteState on src/Route/Bad.elm`.

The rule is registered in `rule-registry.json`, so the completeness check also
guarantees it can never be added without a canary.

**What this does not prove**, and `GUARANTEES.md` must keep saying: a route's
`update` body could still be hundreds of lines of real logic while its `Msg` is
an alias. Catching that needs reasoning about a function body's shape, and an
"is it one expression" approximation rejects legitimate formatting. A4 splits,
truthfully: the type boundary is Box 2, the body shape is Box 1 and is a review
signal.

`canary/src/Route/` is a new canary namespace; the registry's `module` glob and
the existing `review` config pick it up because it lives under `canary/src`.
