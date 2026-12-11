# 09 — Prove a real vertical slice, and test the view

Type: task
Status: resolved
Blocked by: —

## Question

The scaffold has one page (`Home`), one account form page, and 263 lines of
tests. Notes Q5 flags **view correctness** as the most under-weighted risk: an
agent is most plausible and most wrong when it writes a view, and there are
**zero** view tests anywhere in the compared repos.

Also, notes §4's "Multi-page scaling" fog: the flat-`Msg` slice pattern is
unproven beyond two pages.

**Resolve:**
1. Add `elm-program-test` and write **one** real view test that asserts rendered
   text and an interaction (click → model change → re-render). This proves the
   substrate supports view testing before an agent needs it.
2. Expand the scaffold to **three** real pages with distinct shapes (a list, a
   detail, a form) so the flat-`Msg` pattern is demonstrated at a realistic size.
3. Measure: does `Msg` stay legible? If not, record the seam in the map's fog
   rather than hiding it.

This is the ticket that turns "SOTA boilerplate" from a claim into a
demonstration.

## Answer

_(unresolved)_

---

## Resolution

**Three pages with distinct shapes, real view tests, and a measured verdict on
`Msg` legibility.**

### 1. Three pages

| Page | Shape | Route | Slice |
| --- | --- | --- | --- |
| `Home` | list | `/` | `Page.Home` |
| `Account` | form | `/` (bar) | `Page.Account` |
| `OrderDetail` | detail off `:id` | `/order/:id` | `Page.OrderDetail` |

`app/Route/Order/Id_.elm` is the first route with a param. It is also the
strongest test of A4, because a detail page is exactly the shape that usually
becomes a component: elm-pages hands a stateful route its own `Model` and `Msg`,
and the data arrives only at request time. Here the route still declares
`type alias Model = AppModel.Model` and `type alias Msg = AppModel.Msg`, and
`Factory.NoRouteState` rejects the custom-type spelling.

### 2. Where route data enters the model

`preRender` fetches the order at build time and `init` seeds
`OrderDetailModel.order` once. That is the sanctioned direction (framework →
model at init), and it is documented on `OrderDetailModel` with its cost: every
route re-initialises the whole model, so state that must survive navigation
belongs in the URL or a backend. `Shared.Model` is `()`, so there is nowhere else
to hide it.

### 3. View tests

`tests/ViewTest.elm` has 8 assertions across all three pages:
`elm-program-test` drives the real `Browser.element` wrapper for the click →
loading transition, and `Test.Html.Query` asserts rendered text for the
model-driven cases (a real limitation: elm-ui 1.1.8's `Input.text` exposes no
`id`/`aria-label` for `ProgramTest.fillIn`, recorded in the file rather than
hidden).

Fixtures are built from `AppModel.init` and patched, so adding a field to `Model`
does not break three unrelated tests — that would train an agent to "fix" tests
instead of reading them.

### 4. Measurement: does `Msg` stay legible?

At three pages, 12 constructors, yes — but the reason is structural, not
aesthetic, and the number is the evidence:

- Every constructor is a **past-tense fact** (`SucceededLoadOrders`), so the
  `case` in `Update.update` reads as a list of things that happened.
- `Update.update` is one line per constructor delegating to one slice. It grew by
  two lines for the third page, not by a nested `case`.
- `Factory.NoDeadMessage` forces every constructor to be produced, so the type
  cannot accumulate branches nothing sends.

What is **not** proven: legibility at 20 pages. The map's fog said "unmeasured",
and this ticket measures 3, not 20. The honest statement is that the pattern is
demonstrated at a realistic small size with a mechanical guarantee against
accumulating dead constructors; the 20-page claim remains unmeasured and belongs
in the fog rather than in the README.

### 5. Two real defects found while doing this

Both were invisible to the gate, which is the point:

1. **The app did not compile.** `Shared.shell` returned `View msg` instead of the
   framework's `{ body, title }` record, and `Effect` had no `perform`. Every
   check passed. New gate check 7 now runs `elm-pages build`.
2. **The API route served nothing.** `Home` fetched `/api/orders`;
   `Api.routes` returned `[]`. Even after adding the route,
   `ApiRoute.preRender (\_ -> [])` registers the pattern and writes no file, so
   `api-patterns.json` claimed an endpoint with no body. New gate check 8 asserts
   the declared path has JSON on disk, and `tests/ContractTest.elm` asserts the
   client decodes exactly what the server encodes.
