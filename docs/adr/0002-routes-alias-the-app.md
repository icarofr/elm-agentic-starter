# 0002 — Routes alias the app's model and message

## Context

elm-pages gives each stateful route its own `Model`, `Msg`, and `update`. That is
its component boundary, and its starter uses it. Under it, `Page.Home` would be
flat but `app/Route/Index.elm` would declare `type Msg = ...` of its own, so the
architecture claim would be true in `src/` and false in `app/`.

## Decision

Every route aliases:

```elm
type alias Model = AppModel.Model
type alias Msg = AppModel.Msg
```

and its `update` is one line. A route with a real `update` body has become a
component. `Factory.NoRouteState` rejects a route that declares either type as a
custom type.

A route parameter is still text at the boundary. `preRender` resolves it before
the page renders, so a page receives `Maybe Order`, never a half-parsed id, and a
missing id fails the build rather than rendering a page that claims an order
exists.

## Consequences

- `app/Route/**` cannot grow a second state machine, and the rule is checked
  (Box 2) rather than asserted.
- Route data enters the model exactly once, at `init`. The sanctioned direction
  is framework → model; never model → framework.
- **State does not survive navigation.** Each route re-initialises the whole app
  model. Anything that must persist belongs in the URL or a backend. `Shared.Model`
  is `()`, so there is nowhere else to hide it.
- elm-pages 3.x routes return its own `Effect msg`, not `Cmd msg`, and
  `subscriptions` takes `RouteParams -> UrlPath`. The route adapts at exactly one
  point (`Effect.fromCmd`); see [ADR 0003](0003-one-effect-representation.md).
