# 03 — Kill the second effect channel

Type: task
Status: resolved
Blocked by: —

## Question

`CONVENTIONS.md` C1 says: *"There is no `Effect` monad in `src/` … One
representation, one place."* That is **false in the app directory**.

Verified this session: `app/Effect.elm` defines
`type Effect msg = None | Cmd (Cmd msg) | Batch … | GetStargazers … | SetField …
| FetchRouteData … | Submit … | SubmitFetcher …`, and it is live in
`app/Shared.elm` (line 52, 59), `app/Route/Index.elm` (line 95, 108), and
`app/ErrorPage.elm` (line 43, 48). It also drags `Form`, `Http`,
`Pages.Fetcher`, `Browser.Navigation` into the framework layer.

Two problems, and they are different:

1. **It is a lie in the docs.** C1's claim is only true of `src/`; the app layer
   has a second channel. The honest fix is either to remove it or to correct C1.
2. **It is a second channel for real.** `Effect.fromCmd` accepts *any* `Cmd`, so
   the type is a manifest, not a capability limit — exactly notes Q4's verdict.
   Every handler must decide "is this a Cmd or an Effect", and the two drift.

The elm-pages 3.x `RouteBuilder` API is built around `Effect`; the scaffold's
`Route.Index.update` already adapts `Cmd` → `Effect` at the boundary
(`Effect.fromCmd cmd`), which is the *only* legitimate use.

**Resolve:** pick one and make it true:
- **(a)** Delete `app/Effect.elm`'s custom constructors, keep only the thin
  `none`/`fromCmd`/`batch` adapter the framework requires, and make C1 say "one
  effect channel in `src/`; elm-pages' `Effect` is a boundary adapter, confined to
  `app/`." — *or* —
- **(b)** Adopt `Effect` as the one representation everywhere, delete `Cmd` from
  slices, and rewrite C1 to describe that truthfully.

Recommendation in the map body's spirit: **(a)**, because B3/NoRenderEffect and
the tests are built around `Cmd Msg` slices, and (a) is a smaller honest fix than
rewriting every slice.

## Answer

**Option (a), taken further than planned: the shell is now `Msg = Never` and
`Model = ()`, which makes its statelessness Box 3.**

`app/Effect.elm` was rewritten from 160 lines of domain constructors
(`GetStargazers`, `Submit`, `FetchRouteData`, `SubmitFetcher`, `SetField`,
`perform` with a six-field helpers record) to a 50-line **opaque boundary
adapter** exporting only `Effect`, `none`, `fromCmd`, `batch`, `map`. The
constructor is unexposed, so no caller can invent a new effect kind.

`app/Shared.elm` was the bigger find. It declared `type Msg = ClickedMenu` and
built its own `Html.nav`/`Html.ul` — a state machine and a second view hierarchy,
one module above the pages. It is now:

```elm
type alias Msg = Never
type alias Model = ()
shell ... pageView = pageView
```

Three claims became true, each checkable:
- **The shell cannot send a message** — `Never` is uninhabited (Box 3).
- **The shell cannot hold state** — `Model = ()` (Box 3).
- **`src/` cannot speak `Effect`** — new rule `Factory.NoEffectInSlices` (Box 2),
  with canary `canary/src/Violations/SecondEffect.elm`, a false-positive-free
  `Allowed.elm`, and a loud removal check. Verified firing and verified silent
  when the rule is removed.

An important design collision surfaced and was resolved: `NoDeadMessage` requires
every `Msg` constructor to be produced, and an uninhabited `Msg` cannot produce
one. `type alias Msg = Never` (an *alias*, no constructor) is the shape that
satisfies both rules — the same trick `ErrorPage` already used (DC13). A custom
`type Msg = Msg Never` fails `NoDeadMessage`, correctly.

Honest residue: `CONVENTIONS.md` C1 and `GUARANTEES.md` still describe the old
state. Ticket 10 reconciles them.
