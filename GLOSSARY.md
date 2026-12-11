# Glossary

The words this repo uses in a specific way. Read this before naming a domain
thing, and before arguing with a rule.

The rule for an entry: **the code cannot disambiguate it.** A type name and its
module usually say what a thing is, so `Email` needs no entry beyond itself. What
needs an entry is a word the docs use differently from the code, or one word that
means three things. Everything else is ceremony.

## Approval

A term is **approved** only when its row ends with a dated decision citing where
it was settled: an ADR or a repository issue. Without one it is *proposed*, and a
proposed term is not a naming authority yet.

The citation goes in the `Not to be confused with` cell's column, as the last
line of the row: `Approved: <date>, <citation>.`

Check 15 fails on a row marked `type` that has no `Approved:` citation, because a
type is the point at which a word stops being prose and becomes the code's
vocabulary. Concept rows may stay proposed; a type may not.

| Term | Kind | Means here | Not to be confused with |
| --- | --- | --- | --- |
| **box** | concept | What enforces a claim. Box 3 = the compiler; Box 2 = a check in this repo; Box 1 = prose. | A difficulty rating. Also not the guarantee itself: the box is *how*, the guarantee is *what*. See `docs/adr/0010-three-boxes.md`. |
| **slice** | concept | A page's `update`/`view` pair over the flat app `Model` and `Msg`. `Page.Home.update : Msg -> Model -> ( Model, Cmd Msg )`. | A component. A slice has no boundary, no own message type, no `init`. |
| **component** | concept | The *banned* arrangement: a page with its own `Model`/`Msg` and a wrapper constructor delegating to it. | A reusable view function. A plain `view : Model -> Element msg` is not a component and is fine. |
| **shell** | concept | `app/Shared.elm`: the layout and lifecycle adapter elm-pages calls. | A page, or anything stateful. `Model = ()`, `Msg = Never`. |
| **route** | concept | A module in `app/Route/`. The framework boundary: it receives the URL and aliases the app's `Model`/`Msg`. | A page. A route decides *which* page; a page decides *what it does*. |
| **page** | concept | A slice in `src/Page/`, plus the route that reaches it. | A route. See the row above; the words are not interchangeable. |
| **model** | concept | Three distinct things: the app `Model` (one record), a slice's field type (`HomeModel`), and a route's `type alias Model` (the app's, aliased). | "The model" always means the first. If you mean a slice's record, say which slice. |
| **payload** | concept | Data carried by a `Msg` constructor. `SucceededSaveAccount Email` carries a payload. | A child message. A payload is a *value*; carrying another module's `Msg` is the banned shape (`Factory.NoChildMessage`). |
| **effect** | concept | A `Cmd msg`. The one representation of "something happens later". | elm-pages' `Effect msg`, a distinct type confined to `app/Effect.elm`. See `docs/adr/0003-one-effect-representation.md`. |
| **canary** | concept | A file under `canary/src/` that **must** fail its rule. Proves the rule fires. | A test. A failing canary is the expected state; a passing one means the rule is dead. |
| **false positive file** | concept | A file under `canary/src/` that must stay **clean**. Proves a rule is not over-broad. | A canary. Opposite direction: canaries prove firing, these prove restraint. |
| **known limit** | concept | A file the rule is *accepted* not to catch. The gate asserts the rule stays silent there. | A bug, or a TODO. It is a tested fact, and the gate fails if the rule starts catching it (which would mean the note is stale). |
| **triage** | concept | The label a direct dependency gets: a renderer (which type it produces) or `nonRendering`. | A judgement the gate can verify. Check 5 proves the label exists and is not phantom; only a reader proves it is *correct*. See `docs/adr/0007-rendered-types-are-declared.md`. |
| **evidence** | concept | A `canary/src/...` path cited by a row in `docs/GUARANTEES.md`. Check 9 proves it exists. | A test result. Evidence proves a rule *fires on a counterexample*, not that the app is correct. |
| **overclaim** | concept | A prose claim written in the grammar of a guarantee ("cannot", "impossible") without a box. | An opinion. An overclaim is a defect: it teaches an agent to stop verifying. |
| **ratchet** | concept | A list that may only shrink. Today: the comment `allowlist` in `Factory.NoComment`, and the config guard's surface. | A ratchet is not a backlog: an entry whose reason is gone is itself a failure (gate check 13). |
| **Money** | type | Integer cents behind an unexposed constructor. `Money.fromCents : Int -> Money`. Never a `Float`. | A displayed amount. `Money.format` is for display only; the wire stays integer cents.  Approved: 2026-11-20, `docs/adr/0005-opaque-domain-types.md`. |
| **Email** | type | A parsed address behind an unexposed constructor. Only `Email.fromString` produces one. | A `String`. Functions that need a valid address take `Email`, which is the point.  Approved: 2026-11-20, `docs/adr/0005-opaque-domain-types.md`. |
| **Order** | type | A domain record: `id` plus a `Money` total. Owns its own JSON decoder and encoder. | App state. It lives in `src/Domain/`, never in `Model`.  Approved: 2026-11-20, `docs/adr/0005-opaque-domain-types.md`. |
| **RemoteData** | type | `NotAsked \| Loading \| Failure error \| Success value`. Four states, no `Refreshing`. | `Maybe` plus a `Bool`. See `docs/adr/0004-remote-data.md`.  Approved: 2026-11-20, `docs/adr/0004-remote-data.md`. |
| **stand-in backend** | concept | `src/Catalog.elm`: pure in-repo data shared by the API, the pre-render, and the tests. | A fixture only the API can see, which cannot be reused. Replacing it with a database changes one file. |
