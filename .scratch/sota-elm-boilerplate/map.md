# Map — SOTA Elm boilerplate for agentic development

## Destination

A **genuinely state-of-the-art Elm boilerplate** for fully agentic software
development, living in `~/projects/elm-factory-starter`: every guarantee honestly
boxed, every gate self-verifying, every registry derived or exhaustively asserted,
and a working, tested, deployable skeleton an agent can extend **without
weakening the substrate**.

Reaching it means: `npm run verify` passes, *and* has been shown to fail on every
documented evasion; `docs/CONVENTIONS.md` and `docs/GUARANTEES.md` label every
guarantee by box with no overstated Box 3 claims; and an agent can add a page, a
message, an effect, a rule, or a dependency by following the documented path
rather than by guessing.

## Notes

- **Execution is in scope.** This effort overrides wayfinder's plan-only default:
  the user's mandate is "only stop when we have a genuinely SOTA boilerplate", so
  tickets carry work, not just decisions.
- **Teardown is authorised.** "don't be scared of tearing stuff down if needed".
  The one thing that must not be torn down is *honesty about boxes*.
- Skills every session should consult: `grilling`, `domain-modeling`, and for any
  rule work the `writing-for-agents` habit (docs must be machine-followable).
- Prior analysis lives in `../elm-agentic-factory` — `docs/07-synthesis.md`
  (the 10-point gate checklist), `findings/01..08` (the reproduced holes),
  `evidence/ledger.md` (verified claims). **Those are the requirements, not
  background.**
- Ground truth already established this session:
  - `mdgriffith/elm-ui` is declared in `review/rendered-types.json` but is **not**
    an installed dependency in `elm.json` — a manifest/`elm.json` mismatch.
  - `app/Effect.elm` is a **live second effect channel**, used by
    `app/Shared.elm`, `app/Route/Index.elm`, and `app/ErrorPage.elm`, which
    directly contradicts C1's "there is no Effect monad" claim.
  - A registered rule with **no canary** passes the gate (finding 08).
  - `elm-review suppress` exits 0 while errors remain in the JSON report.
  - Lamdera is accepted by the user ("i have no objections"); Q1 is settled.
- **Stack decision already made by the user:** Lamdera is acceptable. This
  unblocks the platform question rather than prejudging it.

## Decisions so far

- [01 — Rule registry drives the gate](issues/01-data-driven-gate.md): one machine-readable registry, all checks derived; a rule with no canary cannot exist.
- [02 — Manifest drift, both directions](issues/02-manifest-drift.md): every installed package must be triaged, every declared one must be installed; 14 phantom declarations removed.
- [03 — Effect is a boundary adapter](issues/03-second-effect-channel.md): `Effect` is an opaque `Cmd` wrapper (`none`/`fromCmd`/`batch`/`map`/`perform`), no domain constructors; `Shared.Msg = Never`, `Shared.Model = ()`.
- [04 — elm-ui as the styling substrate](issues/04-styling-substrate.md): typed layout attributes, `Element Msg` views, one `layout` bridge at the route boundary, raw CSS banned.
- [05 — Route modules cannot hold state](issues/05-route-module-hole.md): the type half of A4 is Box 2 (`Factory.NoRouteState`); the `update`-body half stays Box 1, stated.
- [06 — Domain construction is guarded](issues/06-boundary-decoding.md): `Factory.OpaqueDomain` rejects `Type(..)` exposure on `Domain.*`; verified against the real `Email` module.
- [07 — Dead-message limit is a tested fact](issues/07-dead-message-flow.md): `knownLimit` canary, asserted silent, so the limitation cannot go stale.
- [08 — Diff-based config guard](issues/08-diff-based-config-guard.md): adopted, CI-only; four loosening types caught, approval via `Lint-approved-by:` trailer, no override flag.
- [11 — Raw asset paths banned](issues/11-asset-surface.md): `Factory.NoRawAssetPath` closes the spelling the 404 check could not see.
- [09 — Three pages, real view tests](issues/09-vertical-slice-and-view-tests.md): list/form/detail slice shapes proven; view tests on all three; legibility measured at 3 pages, 20 remains fog. **Found the app did not compile and the API served nothing** — gate checks 7 and 8 added.
- [10 — Docs are machine-linked](issues/10-machine-checked-docs.md): `GUARANTEES.md` cites a canary per Box 2 row, check 9 resolves every citation; Box 1 residue listed; `rendered-types.json` self-contradiction caught.
- [12 — CI runs the gate](issues/12-ci-gate.md): fail-closed workflow, explicit Elm install, guard job with full history. Not verified end to end (no remote).
- [13 — The gate's adversary is a program](issues/13-self-testing-gate.md): the README's pasted failure transcript became `scripts/self-test.sh`, 13 documented evasions applied to throwaway copies and asserted to fail *for the stated reason*, run by CI's `self-test` job — and by the guard, which now refuses a deleted row.

## Not yet specified

- **Generated-code provenance.** `src/Api` is a reserved ignored directory that
  ships empty. Whether generated output gets its own review pass (notes Q6) is
  unclear until there is a generator to point at.
- **`Refreshing` / stale-while-revalidate.** D4 deliberately omits a fifth
  `RemoteData` case. If real pages need it, the policy seam is undefined.
- **Deployment.** The repo has `netlify.toml` and `functions/`; whether the
  boilerplate targets Netlify, Lamdera hosting, or both is not yet shaped.
- **Multi-page scaling, measured at 3 not 20.** The flat-`Msg` slice pattern is
  demonstrated at list/form/detail size with a mechanical guarantee that dead
  constructors cannot accumulate (`Factory.NoDeadMessage`). Whether it stays
  legible at 20 pages is still unmeasured, and is stated as such in `GUARANTEES.md`
  rather than claimed.
- **Auth, sessions, and any state that survives navigation.** `Shared.Model` is
  `()` and every route re-initialises the app model from `init`, so persistence
  has no home. The direction (URL vs backend vs a reintroduced shell model) is
  uncharted, and reintroducing shell state is exactly what `Shared.Model = ()`
  was chosen to prevent.
- **Test-viewer parity.** `elm-pages` has its own `test-viewer`; whether the
  repo's `tests/TestApp.elm` wrapper should be generated from it, or whether the
  two drift, is unknown.
- **Responsive layout.** elm-ui 1.1.8 has no media-query API, so responsiveness
  needs `Device` threaded through the model. That is a change to the flat model
  the whole effort defends, so it is a decision, not a task — and it is blocked
  on nothing, just unshaped. Every current claim is deliberately silent about
  responsiveness rather than implying it works.
- **The `self-test` table's completeness.** 15 rows is what we have been shown to
  fail. Whether it is the *complete* set of evasions is unknowable; what is
  knowable is that adding a check without a row leaves that check's claim as Box 1.
- **`index.js` as the one non-Elm file.** It is load-bearing (the framework
  imports `/index`), it is documented, and it is now boring. Whether a non-Elm
  file should be gated at all (e.g. a lint step over it) is unshaped — today it is
  the only file in the repo with no check beyond "the build fails if it is gone".

## Post-map audit (2026-12-11)

Three defects survived the thirteen tickets and were found by re-running the gate
against the *deliverable* rather than against its checks. Recorded here because a
map that reports a clean audit it did not perform is the failure this repo exists
to prevent.

1. **A fresh clone failed `verify`.** `.elm-pages/` is gitignored and is the only
   tree that imports `app/Route/**`, so check 1 reported the whole of `app/` as
   unused on any tree that had never built. The gate passed in a warm working
   copy and failed in CI and on `git clone`. Fixed by running `elm-pages gen` as
   check 0, with a self-test row that blocks generation and asserts refusal.
2. **`dillonkearns/elm-form` was triaged `nonRendering` while exposing
   `Form.renderHtml : … -> Html`.** Check 5 requires triage but cannot judge the
   label, so the listed hole was already open in the committed manifest. Fixed by
   declaring it under `renderingPackages` and `html`.
3. **Two garbled check citations in `GUARANTEES.md`** ("check 10 in check 9").

Also verified by execution rather than by reading: the dev server boots and
serves `/`, `/order/1`, and `/api/orders` (200, 200, valid JSON); `/account` is
not a URL but a save panel on the index route, which `src/Model.elm` documents;
the served HTML carries only elm-ui's runtime inline styles, so check 11 is not
contradicted by the product; and the two Box 1 URL claims still hold when probed
(`Element.link { url = "/order/1" }` produces no `NoRawAssetPath` finding, and
`Domain.Email exposing (Email(..))` does not compile).

## Out of scope

- **Building the actual product** on top of the boilerplate (domain features,
  real pages, real backend resources). The destination is the *substrate*.
- **Redesigning elm-pages / Lamdera / elm-review themselves.** We consume them.
- **A GraphQL backend.** `blueprint_ash` is a separate effort; this repo only
  reserves the generated-code directory.
