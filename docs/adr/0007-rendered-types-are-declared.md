# 0007 — Rendered types are a declared list

Rewritten on 2026-12-13, because the example named a package the repo no longer
installs. The decision is unchanged; the illustration was elm-ui's `Element` and
is now `Html`.

## Context

"Does this function render?" is the question the effect-in-view rule rests on.
Answering it structurally means walking into the rendered type itself, and that
is impossible for a type from a dependency: `elm-review` cannot inspect a
package's private modules. (When this decision was written the rendered type was
elm-ui's `Element`, whose `Internal.Model` is unexposed. The substrate is now
plain `Html`, whose representation is still not something a rule can walk. The
decision is unchanged; only the example is.) The walk was attempted and
abandoned.

A name list of rendered types cannot be complete by construction, so the failure
mode is a type missing from the list: the rule then silently classifies a view as
not-a-view.

## Decision

`review/rendered-types.json` declares, explicitly:

- `renderingPackages`: package → the rendered type it produces,
- `nonRendering`: every other direct dependency, with a reason,
- `renderedTypes`: the type names the rules special-case.

`scripts/verify.sh` check 5 asserts all three against `elm.json` in **both**
directions: every direct dependency is triaged, no declaration names an absent
package, and the JSON agrees with `foreignRenderTypeNames` in `Factory.Types`.

Rendered-ness asks *is this rendered output*, not *does this type contain a
rendered type*. A record whose fields are functions is a callback record, not a
view; `app/Shared.elm`'s `SharedTemplate` is the case that forced the
distinction.

## Consequences

- Installing a UI package cannot open the gap silently: it fails the gate until
  it is triaged.
- The triage *label* is still a human judgement. Check 5 cannot verify that a
  package labelled `nonRendering` does not render — that was a live bug, with
  `dillonkearns/elm-form` labelled `nonRendering` while exposing
  `Form.renderHtml : ... -> Html`. It is now declared under `html`.
- Declaring a type before its package is installed is deliberate: it means
  installing the package later cannot skip the declaration.
