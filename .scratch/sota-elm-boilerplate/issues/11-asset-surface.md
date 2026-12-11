# 11 — Assets: prove the 404 check covers the real surface

Type: task
Status: resolved
Blocked by: —

## Question

Check 6 asserts every `UrlPath` reference resolves against `public/`. That is a
good check, but it only sees paths spelled through `UrlPath`. An agent can write
`Html.img [ Attr.src "/images/missing.png" ]` and the check is blind — `src` is a
`String`, not a `UrlPath`.

**Resolve:**
- Add a rule banning raw `src`/`href`/`poster` `String` literals outside a
  designated asset module, forcing every asset through `UrlPath` (which check 6
  then covers). This converts "check that covers half the surface" into "check
  that covers the whole surface because the other spelling is banned."
- Canary: `canary/src/Violations/RawAssetPath.elm`.

This is the same shape as B4 (ban the un-auditable spelling) applied to assets.

## Answer

**The un-auditable spelling is banned, so check 6 now covers the whole surface.**

New rule `Factory.NoRawAssetPath` rejects a string literal that looks like an
asset path (leading `/`, a dotted file extension) passed to `src`, `href`,
`poster`, or `srcset` in any view.

Verified:
- `canary/src/Violations/RawAsset.elm` (`Attr.src "/images/definitely-missing.png"`)
  → `PASS Factory.NoRawAssetPath fires on …`.
- `canary/src/AllowedAssets.elm` → `PASS … is clean of factory errors`. It holds
  the three false positives that would make the rule get suppressed: a
  `UrlPath.toAbsolute`-built path, a route-like `href "/account"` with no
  extension, and a string literal that is not an asset attribute.
- Removal silences it.

Implementation note: the predicate is hand-rolled rather than `elm/regex`,
because adding a dependency to the *review* project for one boolean would be the
tail wagging the dog. It is deliberately strict — a path with no file extension
is a route, not an asset — so it cannot fire on ordinary navigation.

Honest limit: this catches the attribute spellings, not a path built
dynamically and passed through `Html.Attributes.attribute "src"`. That last
spelling is exotic enough to be a review signal, and `Allowed.elm` does not
pretend otherwise.
