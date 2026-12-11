# 04 — Decide the styling substrate (elm-ui vs typed tokens vs elm-css)

Type: grilling
Status: resolved
Blocked by: —

## Question

B4 bans raw `style`/`class` outside `Design.Tokens.elm`, and `Design.Tokens`
currently exports exactly one function (`heading`) using `Attr.class "heading"`.
Meanwhile `review/rendered-types.json` declares elm-ui (`Element`) as a renderer,
and `elm.json` does **not** install elm-ui.

So the repo has three half-states and needs one:
- **elm-ui 1.1.8** — typed layout, but no responsiveness without threading
  `Device` through the model (notes Q2), and `Element` is a foreign render type
  the rules must special-case.
- **Raw `Html` + `Design.Tokens`** — what ships now; type-checked only in the
  sense that tokens are a finite named set.
- **`rtfeldman/elm-css`** — already an *indirect* dependency; compiles styles to
  typed values and a stylesheet, works under SSR, and does not introduce a second
  render type.

The question the user must answer: **which one is the boilerplate's opinion?**

This is a grilling ticket because it is a taste-and-tradeoff decision with no
single machine-checkable answer, and it determines whether ticket 02 removes
`Element` from the manifest or installs elm-ui.

Constraints that bracket the answer:
- SSR (elm-pages) — elm-ui 1.1.8's runtime stylesheet is an SSR hazard (Q3).
- `Element Never` composition — a genuine Box 3 win, but only if elm-ui is used.
- An agent must be able to follow it without inventing class names.

## Answer

**elm-ui 1.1.8.** Installed as a direct dependency. `src/Design/Tokens.elm` was
rewritten from a single `class`-based `heading` into a typed design system
(`layout`, `page`, `h1`, `p`, `row`, `column`, `card`, `button`, `textInput`), and
both pages now return `Element Msg` instead of `Html Msg`.

Consequences, all enforced by code:
- **Zero raw `Html` in views.** `Html.div`/`Html.button`/`Html.input` count in
  `src/` is now 0 (was 7).
- **One `layout` bridge.** `Design.Tokens.layout` is called exactly once, in
  `app/Route/Index.elm`. `Element.layout` is the only path from `Element` to
  `Html`, so a page cannot emit arbitrary HTML.
- **`Element` is already a foreign render type** in `Factory.Types`, so
  `Factory.NoRenderEffect` classifies the new views with no rule change.
- **Raw CSS has nothing left to launder.** `textInput` requires a `label`, and
  `Element.htmlAttribute` (the one escape hatch back to raw `Html.Attribute`) is
  banned by `NoRawStyle` — see ticket 04's follow-on.
- Speculative API deleted rather than exempted: `h2` and `Attr` had no caller, so
  `NoUnused` correctly reported them and they were removed. An unused export in a
  design system is the drift this whole effort is against.

Known cost, accepted: elm-ui 1.1.8 has no media-query API, so responsiveness
requires threading `Device` through the model (notes Q2/Q3). The scaffold ships
no responsive layout, so nothing is broken today; the seam is recorded in the
map's fog.

## Follow-on found by audit (this session)

The claim *"raw CSS has nothing left to launder"* was **false in two ways**, and
both were invisible to `Factory.NoRawStyle`:

1. **A hand-written `style.css` shipped at the repo root**, injected into every
   page by `headTagsTemplate` in `elm-pages.config.mjs`. Its single declaration
   duplicated the body font `layout` already sets through `Font.family`. The rule
   walks Elm, and a `.css` file is not Elm, so no Box 2 check could see it. Found
   by reading the config, not by any gate. **Fixed:** stylesheet deleted, the
   `<link>` removed, and **check 11** now walks the tree for any `.css` file and
   any injected `stylesheet` link.
2. **`Attr.attribute "style"` and `Element.htmlAttribute (Attr.style …)`** — the
   generic constructor and elm-ui's documented escape hatch — both passed the
   rule. A canary was added for each (`StyleGeneric.elm`, `StyleLaunder.elm`) and
   the rule's AST visitor was extended to catch both.

The lint from this: a rule over one syntax cannot cover a second syntax. The
resolution is that the claim is now split — *Elm-level* raw styling is Box 2
(the rule), and *tree-level* raw styling is Box 2 (check 11) — with each half
naming the other in the docs.
