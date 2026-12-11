# 02 — Manifest drift must be bidirectional

Type: task
Status: resolved
Blocked by: 04

## Question

`review/rendered-types.json` and `elm.json` disagree **today**, and check 5 only
checks one direction.

Verified this session: `mdgriffith/elm-ui` is listed under `renderingPackages`
and `ui`, and `Element` is in `renderedTypes` / `foreignRenderTypeNames` — but
elm-ui is **not** an installed dependency. Meanwhile `elm/svg`,
`elm-community/html-extra`, `dillonkearns/elm-markdown`, `terezka/charts`, and
`lamdera/lamdera` are declared renderers that are not installed either, while
`elm/browser` is installed and triaged `nonRendering` despite exposing
`Browser.Navigation` (fine, not a renderer).

The one-directional check ("every *installed* renderer is declared") means the
declaration can list phantom packages forever, and the gate stays green. It also
means `foreignRenderTypeNames` can name `Element` when nothing can produce one.

**Resolve:** make the manifest check bidirectional:
- every installed direct dependency is triaged (already done), **and**
- every entry in `renderingPackages` / `ui` / `svg` / `html` / `nonRendering` /
  `rendereredTypes` corresponds to something installed (or is explicitly marked
  as a *reserved* entry with a reason), **and**
- every type in `foreignRenderTypeNames` is reachable from an installed package.

Then decide elm-ui's fate — installed-and-used, or removed from the manifest —
which is ticket 04's decision.

## Answer

Check 5 is now **bidirectional**, and both halves were proven to fire.

Verified failures (each reproduced, then restored):
- `terezka/charts` added to `renderingPackages` while not installed →
  `FAIL … is declared in rendered-types.json but is NOT installed — a phantom
  renderer declaration protects nothing`.
- A nonexistent package appended to `nonRendering` →
  `FAIL … is in nonRendering but is NOT installed — remove the stale triage
  entry`.

What changed:
- **`installed` is derived from every manifest**, not just `elm.json` direct:
  `elm.json` `dependencies.{direct,indirect}`, `test-dependencies.{direct,indirect}`,
  and all of `review/elm.json`. That is what made phantom detection possible —
  the old check compared the manifest only against `direct`.
- **14 phantom declarations deleted.** `terezka/charts`, `elm-community/html-extra`,
  `dillonkearns/elm-markdown`, `elm-explorations/markdown`, `elm/svg`,
  `lamdera/lamdera`, `dillonkearns/elm-graphql`, `jfmengels/*`, and others were
  named but never installed. `renderedTypes` lost `Svg` for the same reason.
- **Indirect dependencies are deliberately not triaged.** A package you cannot
  import cannot be called from a view, so requiring a triage line for it would be
  a list nobody could act on. The triage requirement stays on `direct`, where it
  earned its keep.
- **`renderedTypes` names are checked against their owning package**, so the
  classifier cannot special-case a type nothing can produce.

`elm/svg` is gone rather than installed: no view needs it, and installing a
package to keep a manifest line alive is the tail wagging the dog. Adding SVG
support later is a visible diff in this file plus `elm install`.
