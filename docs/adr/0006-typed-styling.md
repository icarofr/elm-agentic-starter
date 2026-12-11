# 0006 — Typed styling, no raw CSS

## Context

A raw `style` or `class` string is a design decision no compiler and no reviewer
can audit. An agent picking values will pick a different `13px` next time, and
spacing drifts page to page. `elm-review` can see a `style` attribute; it cannot
see a `.css` file at all.

## Decision

Styling is **elm-ui attributes**, which take `Int` and closed types:

```elm
Element.el [ Font.size 32, Font.bold ] (Element.text "Orders")
```

There is no way to spell `"margin-top: 13px"` that compiles. `Design.Tokens` is
the only module that chooses values; pages compose those tokens.

Enforcement is layered because the evasions have different shapes:

- `Factory.NoRawStyle` bans `style`, `class`, `classList`, the generic
  `Attributes.attribute "style"`, and `Element.htmlAttribute` laundering.
- Gate check 11 bans a `.css` file anywhere in the tree and a stylesheet `<link>`
  injected from `elm-pages.config.mjs`, because the AST rule cannot see either.

## Consequences

- A design change is one edit in `Design.Tokens`, and every page follows.
- Pages cannot emit arbitrary HTML: `Element.layout` is the only bridge, called
  once at the route.
- The `NoRawStyle` exemption on `Design.Tokens` exists for auditability, not
  necessity: elm-ui has no raw CSS to launder, and one named module is easier to
  audit than a scattered exception.
