# 15 — Navigation URLs are convention, not a check

Type: task
Status: open
Blocked by: —

## Question

`Design.Tokens.link` is where a navigation URL should be built, but nothing
enforces it. `Element.link` takes a plain `String`, so a page can write
`Element.link [] { url = "/order/1", label = ... }` and it compiles clean:

- `Factory.NoRawStyle` bans styling attributes, not `url`.
- `Factory.NoRawAssetPath` fires only on asset-shaped literals (a leading `/`
  plus a file extension), and `/order/1` has neither.

The old comment on `link` claimed the rule refused this. It did not — a Box 1
claim labelled Box 2, caught by writing the offending link into `src/` and
watching review pass. That comment is now deleted; this issue is the trace it
referred to.

## Why it matters

A route rename is then a grep for interpolated paths rather than one edit, and an
agent adding a page will inline whichever spelling it saw last. The cost is small
per instance and compounds across pages.

## Options

1. **A rule rejecting non-asset `href`/`url` literals inside `src/Page/**`.** The
   obvious move. It needs its own canary and a `falsePositive` case, and it must
   except asset paths that legitimately belong to `<img>`/`<link>` — which is why
   the asset rule is separate and this one would need to defer to it.
2. **Leave it Box 1 and say so.** It is already listed in `GUARANTEES.md` Box 1.
   The honest downside: an agent reading only `CONVENTIONS.md` may assume
   `link` is enforced.

Whichever is chosen, `GUARANTEES.md` and `docs/adr/0006-typed-styling.md` must
agree with the answer.

## Resolution

Unresolved. This issue exists because the comment that documented the gap was an
excuse: it recorded an unenforced rule next to the code, where it read as settled.
