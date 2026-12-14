# CONVENTIONS

The rules that shape this repository, each labelled with **which box enforces it**.

## The three boxes

Every guarantee in a codebase sits in one of three boxes. The difference between
them is *who has to behave* for the guarantee to hold.

| Box | Enforced by | Holds if… |
| --- | --- | --- |
| **1** | Prose, comments, prompts, review | a human or agent **chooses** to comply |
| **2** | A check on *this* codebase (compiler errors, `elm-review`, tests, the verify script) | the check still exists and still asks the right question |
| **3** | The language and runtime, for **all** programs | always — there is nothing to forget |

The governing question for this boilerplate is the factory criterion:

> Which substrate has the fewest correctness guarantees that depend on an agent
> behaving, and the most that are machine-checked?

So every rule below states its box. Box 3 means the language rejects the
alternative outright. Box 2 means a check in this repo rejects it — and the check
has to keep existing and keep asking the right question.

**This repo overstated its boxes in a previous version.** A1 and several
Environment claims said Box 3 and were Box 2. The correction is in the entries
themselves, and `docs/GUARANTEES.md` keeps the accounting.

---

## A. Shape: one model, one message type

### A1 — One flat `Model`, one flat `Msg` · **Box 2**

Both live in `src/Model.elm`. There is no `Model.Home`, no `Msg.Home`, and no page
with its own message type.

**This is Box 2, and the distinction is the most important correction in this
repo.** Elm *does* let you nest:

```elm
type Msg = Child Page.Child.Msg   -- compiles
view = Html.map Child Page.Child.view
```

That is the actual nested-component shape, and `elm make` accepts it. Nothing in
the compiler rejects it; the only friction is ergonomic. So "nesting does not
compile" is false, and an agent that believes it will stop checking.

What is true: `Factory.NoChildMessage` rejects any `Msg` constructor whose single
payload is a **foreign custom type**, unless that type is listed in
`allowedPayloads`. Ban that shape and nesting cannot be written *without tripping
the check*.

The rule deliberately keys on foreignness rather than on the name `*Msg`. The
first version keyed on names, so `Page.Kid.Action` compiled **and** passed review
silently. `canary/src/Violations/Renamed.elm` is the standing counterexample, and
`verify` requires the rule to fire on it.

**What is still allowed.** A message may carry a domain type from another module
(`SucceededSaveAccount Email`) — an opaque value crossing a message boundary is
the good case. It does that by being in `allowedPayloads`, which is a visible diff
and a reviewable statement that the type is data, not a component.

**The upgrade over elm-taco-donut** is narrower than a previous draft claimed. Its
2017 advice — flat model, flat msg, update slices — could only be *recommended*.
Here it is *checked*. Checked is not guaranteed, and saying so is part of the
substrate's value.

### A2 — Pages are update slices · **Box 2**

```elm
Page.Home.update : Msg -> Model -> ( Model, Cmd Msg )
Page.Home.view   : Model -> Html Msg
```

A page takes the whole app model and returns a new one, changing only its own
field. There is no `init`, no local subscription, no lifecycle. Because the page
has no type of its own, it has no boundary to hide behind; every state change is
a case in a function the compiler checks for completeness against the single
`Msg`.

The sub-record helper (`withHome`) exists because Elm has no `{ model.home | x }`
syntax. It lives in the page, not in `Model`, so a page owns the shape of its own
state.

### A4 — The route is the only boundary · **Box 1**

`app/Route/*.elm` is the one place that knows both the framework and the
application. It declares `Data` (fetched by `BackendTask`, never in a view) and
delegates `update`/`view` to the slices.

**The load-bearing trick:** a stateful elm-pages route requires its own `Model`
and `Msg`, which is exactly the component boundary we are trying to avoid. So the
route *aliases* the app's:

```elm
type alias Model = AppModel.Model
type alias Msg   = AppModel.Msg
```

An alias adds no constructors. The program keeps exactly one `Model` type and one
`Msg` type, the route's `update` is one delegation to `Update.update`, and
interactivity is preserved. If a route's `update` ever needs a body longer than
that delegation, the route has become a component — that is the signal to look
for in review.

**Split: the alias is checked, the delegation is not.**

`Factory.NoRouteState` (ticket 05) walks `app/Route/**` and rejects a route module
that declares `Model` or `Msg` as a **custom type** rather than a `type alias` of
the app's. That closes the type half: a route-local state machine has to be
spelled `type Msg = ...`, and that spelling is now rejected. The canary is
`canary/src/Route/Bad.elm`; the sanctioned alias spelling is
`canary/src/Route/Good.elm`, asserted clean, because a rule that rejects the alias
would push agents *toward* the custom type.

What remains **Box 1**: a route whose `Msg` is correctly aliased but whose
`update` body grows three hundred lines of real logic. Catching that needs
reasoning about a function body's shape, and an "is it a single expression"
approximation rejects legitimate formatting. This is a review signal, and
`docs/GUARANTEES.md` records it under Box 1.

---

## B. Views render; they do nothing else

### B1 — Rendered output is identified structurally · **Box 2**

`Factory.NoRenderEffect` asks *does this return type contain a rendered type?*,
walking records, tuples, and type arguments.

The version it replaces asked *is the return type named `Html` or `Svg`?* That
list could not be complete (every UI package adds a type) and could not see
through a record. `{ title : String, body : List (Html msg) }` — elm-pages' own
`View` shape — passed straight through.

### B2 — Prefer purity in the type · **Box 1**

When a view genuinely renders static content, give it `Html Never`. A view that
cannot produce a message cannot run an effect, and that is checked by the
compiler rather than by a rule.

**Box 1, previously mislabelled Box 3.** The underlying fact is Box 3 — a
`Html Never` genuinely cannot carry a message. But this entry is *advice about how
to annotate*, and nothing enforces it: any view may be annotated `Html Msg` and
obtain a message channel it never uses. The box belongs to the rule as written, and
the honest label for "prefer this annotation" is Box 1. The scaffold itself does
not use `Html Never` anywhere, which is exactly why claiming it would be
misleading.

### B3 — No transport modules in rendering functions · **Box 2, with a Box 3 floor**

`Factory.NoRenderEffect` forbids `Http`, `Graphql.*`, `Pages.Fetcher`,
`Browser.Navigation`, `Task`, and friends from any function whose return type
contains a rendered type — including transitively, through helpers one or more
calls away.

Resolution goes through `ModuleNameLookupTable`, so `import Http as H` does not
evade it. That is a real fix: the previous version matched the module name as
text, and `import Http as H` compiled *and* passed review.

**The floor underneath it:** even if a view named a transport module, it could not
*execute* anything. A `Cmd` built inside a view is discarded by the runtime,
because `view` returns `Html`. "Views cannot execute effects" is box 3;
"views cannot name transport" is box 2 hygiene that keeps the intent legible.

### B4 — Styling is typed classes; one named stylesheet · **Box 2, in three halves**

The claim is *"no raw CSS"*, and it needs three checks because raw CSS and raw
class strings have different syntaxes, and one of them is not Elm at all.

**Elm-level (`Factory.NoRawStyle`).** Bans `Html.Attributes.style`, `.class`,
`.classList`, and the generic `Html.Attributes.attribute "style"` outside
`src/Design/Tokens.elm`. The generic spelling has a canary
(`Violations/StyleGeneric.elm`) because an earlier version caught only the named
functions, so `attribute "style"` compiled clean.

**A class the extractor cannot see (`Factory.ClassesAreLiteral`).** Every class is
a typed value (`Tw.p Theme.s4`), so a misspelling does not compile. But
`elm-tailwind-classes` extracts by walking syntax: `classes (List.map Tw.p xs)`,
`classes [ Tw.gap param ]`, and `classes (a ++ b)` all compile, render the class
into the DOM, and generate no rule. The rule rejects every shape the extractor
cannot read, naming the expression. See ADR 0024.

**Output-level (checks 11, 11b, 11c).** Three facts no AST rule can see:

- check 11 — exactly one `.css` file exists, by literal path (`app/style.css`),
  and it is imported from `index.js` so Vite owns it. A new stylesheet fails by
  name.
- check 11b — every class in the built HTML has an exact rule in the built CSS,
  parsed by selector and unescaped, not by substring. It also enforces a surplus
  ratio, which is what catches Tailwind scanning the generated `.elm-tailwind/`
  catalog (175 KB before the fix, 8.2 KB after).
- check 11c — `raw` is confined to `Design.Tokens` with a budget of two, and no
  literal is spelled twice anywhere. This is `Factory.NoRawLiteralEscape`, a rule
  rather than a script, because the two regex versions of it could not see
  `import Tailwind exposing (raw)` or an aliased `T.raw` (ADR 0026).

`app/style.css` holds only what Elm cannot express: `@theme` tokens, `body`
typography, and `@font-face` metric overrides. Every colour, font, and radius
name used by the app is declared there once and referenced through the generated
`Theme` module.

An agent that can write `style "margin-top" "13px"` will, and will pick a
different 13px next time. `class` is banned for the same reason as a hallucinated
function name: it is a name the compiler cannot check.

The general lesson, which is why both halves are documented together: **a rule
over one syntax cannot cover a second syntax.** When a claim spans Elm and non-Elm
files, it needs a check over the tree, not a smarter AST walk.

### B5 — Asset paths are built, not spelled · **Box 2**

`Factory.NoRawAssetPath` rejects a literal asset path passed to `src`, `href`,
`poster`, or `srcset` (`Attr.src "/images/icon.png"`). Gate check 6 resolves asset
references against `public/` — but only the ones spelled
`[ "images", "icon.png" ] |> UrlPath.join`, because that is the shape it parses. A
raw string is invisible to it, so a missing file ships as a 404 that only a
crawler or a user hits.

The canaries are `canary/src/Violations/RawAsset.elm` (must fire) and
`canary/src/AllowedAssets.elm` (must stay clean).

**Stated limit:** the rule fires only on *asset-shaped* literals — a leading `/`
with a file extension. It deliberately does not fire on `{ url = "/account" }`, so
route links are not covered; see the Box 1 note in `docs/GUARANTEES.md`.

---

## C. Effects have one home

### C1 — Only `update` produces `Cmd`/`Sub` · **Box 2 + Box 3**

There is one `Update.update` at the root, and it dispatches to slices. Slices
return `Cmd Msg`; the only `Cmd` producer in `src/` is `Requests.elm`, and a view
never names it. There is no `Effect` monad in `src/`. Every `app/Route/**` module
adapts the one `Cmd` to elm-pages' `Effect` at the boundary and nowhere else —
`Effect` is a three-function adapter (`none`, `fromCmd`, `batch`) plus `map` and
`perform`, not a vocabulary of effects.

**Box 2 + Box 3, and the split matters.** "A view cannot execute an effect" is
Box 3 — a `Cmd` built in a view is discarded. "No module that renders may *name* a
transport module" is Box 2, enforced by `Factory.NoRenderEffect`. The compiler
guarantees the first; only the rule keeps the intent readable.

The elm-pages starter ships `Effect msg` with domain constructors —
`GetStargazers`, `Submit`, `FetchRouteData`, `SetField` — and a `perform` taking a
six-field record of fetcher helpers. That creates a *second* effect channel: every
handler must decide whether an effect is a `Cmd` or an `Effect`, and the two
disagree over time. Here `Effect` wraps a `Cmd` and offers no way to name a
domain effect, so there is nothing to disagree about. `Factory.NoEffectInSlices`
keeps `src/` from importing it at all.

---

## D. Data has a shape, so it is not a `String`

### D1 — Opaque domain types · **Box 3**

`src/Domain/*.elm` exposes a type but not its constructor.

```elm
type Email = Email String       -- constructor unexposed
fromString : String -> Result String Email
```

An `Email` can only exist if it came through `fromString`. No view, decoder, or
agent can conjure one, so a function taking `Email` needs no defensive check.
This is box 3: the illegal state is unrepresentable, not policed.

`Money` is stored as integer cents. `Float` money is not a bug in anyone's code —
it is what floating point is — and every future agent would inherit it.

### D1b — Opacity is checked, not assumed · **Box 2**

`Factory.OpaqueDomain` rejects any `Domain.*` module that lists a custom type as
`Type(..)` in its `exposing` list. The D1 row above is Box 3 *because the
constructor is unexposed*; `exposing (Email(..))` is a two-character diff that
moves the whole guarantee to Box 1, and nothing in the compiler objects.

The canaries are `canary/src/Domain/Forgeable.elm` (must fire) and
`canary/src/Domain/Sealed.elm` (must stay clean — a rule that also fires on the
correct spelling would be suppressed).

**Stated limit:** the rule keys on the `Domain.` prefix, because that is the
declared home for the pattern. A second opaque type under some other module name
is not covered; a repo-wide "every single-argument custom type is opaque" rule
would false-positive on unions and state machines.

### D4 — Four-state `RemoteData` · **Box 3**

`NotAsked | Loading | Failure err | Success value`, never `Maybe a` plus
`isLoading : Bool`. The `Maybe`-plus-boolean version allows "loading and also has
stale data" as a *representable* state, which every view must then interpret,
differently each time. Four cases make the view four branches and nothing else.

Deliberately absent: a `Refreshing` case. Stale-while-revalidate is a policy on
top of this type (keep the last `Success` alongside), not a fifth case that every
view must handle.

### D5 — Generated types are committed, never edited · **Box 1**

Nothing in this scaffold is generated. The shape to follow is fixed: generated
output is committed so a build does not depend on a schema server, and its
directory is listed in `ignoredDirectories` so `NoUnused` does not report the
generated surface.

`src/Api/` and `gen/` are the reserved names — `src/Api/` for `elm-graphql` output
and `gen/` for schema-generated code. Neither exists today; both are already in
`ignoredDirectories` (with a reason, in `docs/lint-opt-outs.md`) and in
`generatedOutput`, so the day one is generated the exclusion is already declared
rather than improvised.

Check 5 is what makes this more than advice: a directory may only be ignored if it
is named in `generatedOutput`, so deciding to generate code is a visible manifest
edit. ADR 0009 records the confinement.

---

## E. Names state facts

Section numbers follow the `elm-agentic-factory` repo's conventions document,
which is not part of this tree, with `E6` added here. Gaps are deliberate: `A3`,
`C2`, `C3`, `D2`, `D3`, and `E3` are in the source document but are not rules in
this repo, and renumbering would break the cross-references in the ADRs.

### E1/E2/E4 — Message naming · **Box 2**

`Factory.MessageNaming` enforces:

- **E4** no `Noop` / `NoOp` / `Nop` / `None`
- **E2** no `Got*` (the structural ban is `NoChildMessage`; this is the readable half)
- **E1** no `Set*` / `Update*` / `Save*` / `Load*` followed by a capitalised word

A message is a **past-tense fact about what happened**; `update` decides what it
means. Instructions move the decision into the view, which is where it does not
belong. This is lifted from Effect UI's `LLMS.md`, which is the best agent-facing
message spec available and is language-independent.

The prefix check is "prefix followed by a new capitalised word", not
`String.startsWith`. The naive version flagged `UpdatedSearch`, a perfectly good
past-tense fact — and a rule that rejects correct code gets suppressed, and a
suppressed rule protects nothing.

**Deliberately not checked:** the past-tense form itself. "Ends in `ed`" rejects
`Clicked`/`Toggled` inconsistently and false-positives on domain nouns. Style that
cannot be checked exactly is better left to review than approximated by a rule
that is wrong ten percent of the time.

### E6 — Every message is produced · **Box 2**

`Factory.NoDeadMessage` requires every `Msg` constructor to be **constructed**
somewhere in the project, not merely matched.

`E6` is a repo-local number: the source taxonomy stops at `E5` (a parent's message
for a child's event names the child), which `NoChildMessage` already handles
structurally and `MessageNaming` handles by banning `Got*`.

`NoUnused.Exports` does not do this. It looks at *references*, so a constructor
that appears in a `case` branch counts as used even when nothing in the program
ever sends it — and `update`'s catch-all makes the gap invisible. The scaffold
shipped five such constructors before this rule existed.

The check is positional rather than flow-sensitive: a constructor counts as
produced when it is an **argument** of an expression, and a constructor inside a
`List Msg` literal does not count (that bypass shipped as `ghostList = [
ClickedGhost ]` plus `List.length`). What it still cannot see is a constructor
handed to a function that discards it. That limit is stated in
`docs/GUARANTEES.md`.

---

## F. The code explains itself

### F1 — Comments record nothing; decisions go to ADRs · **Box 2**

`Factory.NoComment` rejects any comment in an Elm module outside the `@docs` line
Elm requires. The census that produced this rule (ADR 0014) found four kinds of
comment — tautology, excuse, stale, and decision record — and only the last earns
its token cost. A stale comment is worse than no comment: it sits next to code it
no longer describes and reads as authority.

Decisions live in `docs/adr/`, one file per decision, numbered and indexed. Gate
check 17 keeps the numbering unique and gapless and refuses an edit to a past ADR
(they are append-only); check 13 keeps `allowlist` in `Factory.NoComment` equal to
the set of files that actually still carry comments, in both directions.

The canary is `canary/src/Violations/Comment.elm`. When you want to write a
comment, use `.claude/skills/delete-comment`: it either deletes the comment or
promotes what it says into an ADR.

**Stated limit:** the rule inspects Elm comments. Markdown prose — this file
included — is unchecked by it, which is why `docs/GUARANTEES.md` names "prose
matching code" as Box 1.

---

## G. The gate verifies itself

### G1 — `scripts/verify.janet` · **Box 2**

Nineteen checks, numbered 0–18. `docs/GATE.md` is the authoritative list, one row
per check with the failure it prevents. **This section deliberately does not
reproduce it**: a second copy is a cache, and the copies that existed had both
rotted — this one claimed "Fifteen", and `verify.janet`'s own header claimed "Ten"
while listing twelve and running nineteen. What belongs here is the small set
whose *absence* was an architecture bug rather than a doc or hygiene bug — those
are kept because the reasoning belongs with the rule set. Each of these has failed
in a real project before the check existed:

1. **The application itself passes.** `elm-review --config review` runs over
   `src/` and `app/` and requires **zero** findings. This is the check the gate
   was missing entirely for one round: checks 2 and 4 are statements *about the
   rules*, and both could be green while `src/` contained a nested component.
   `Html.Attributes.style` in `src/Page/Account.elm` used to compile, format
   clean, and pass `verify` with exit 0.
2. **Manifest.** Every id in `requiredRuleIds` is registered in the compiled
   `config`, proven by `elm-review --rules <id>`, which errors on any id that is
   not. The previous version grepped the manifest across `review/src`, which
   matched the manifest itself.
3. **Canaries fire, and only there.** `canary/src/Violations/*.elm` must each
   trip their own rule, and `canary/src/Allowed.elm` must report **zero** factory
   errors. Assertions run against elm-review's JSON report, not scraped text.
4. **Rule removal is loud, and specific.** For *every* rule, removing it from a
   copy of `config` must silence *that rule's* violation — not merely make review
   fail, which unrelated `NoUnused` noise can do.
5. **Declared UI, and no ignored application directory.** Every rendering package
   installed in `elm.json` is declared; `rendered-types.json` and
   `foreignRenderTypeNames` cannot drift; **no entry in `ignoredDirectories` may
   live inside a `source-directories` path unless it is named in
   `generatedOutput`**; and silencing cannot route around that binding at all —
   `Rule.ignoreErrorsForFiles` is refused, and `ignoreErrorsForDirectories` may
   appear exactly once. The check also refuses a *phantom* declaration (a package
   named in the manifest that is not installed), a package listed both as a
   renderer and as `nonRendering`, and a rendered type whose owning package is
   absent. That closes the cheapest attack left in the repo: adding `src/Page` to
   `ignoredDirectories` turned every rule off in the directory holding every page,
   with the gate green.
6. **Every metadata asset path resolves** against `public/`.
7. **Formatting and tests** (check 10): `elm-format --validate` and `elm-test`.

Note that this list has drifted from the script before, so treat `docs/GATE.md`
as the index and these seven as the rationale.

Check 5 also requires every **direct dependency** to appear in
`renderingPackages` or in `nonRendering`. Deciding "does this package render?"
needs its exposed types, which elm-review cannot read from a dependency, so the
map can never be exhaustive — but an undeclared renderer used to pass silently,
and now it is a one-line decision in the same diff.

The **false-positive half of check 3 matters as much as the rest**. A rule that
flags everything passes a "does it fire" test while being useless. `Allowed.elm`
contains a locally-declared message type used as a payload, plain-data payloads, a
view returning a record of `Html`, a `render*`-named pure function, and a command
produced in `update`.

Both failure modes have been demonstrated: removing a rule from `config` produces
`manifest lists Factory.NoChildMessage but it is NOT registered`, and a violation
in `src/` produces `Factory.NoRawStyle reports 1 finding(s) in src/ or app/`.

---

## What is deliberately *not* here

- **A second styling system alongside Tailwind.** `elm-css` injects a hidden
  `<span>` as the first child of every styled node, which shifts DOM sibling
  indices; `elm-ui` cannot express a theme token or compose `Html` without a
  laundering call. Both are recorded as rejected in ADR 0006. Two systems claiming
  the cascade is a precedence bug waiting to happen, and neither buys back the
  compiler check `elm-tailwind-classes` already gives.
- **A `Refreshing` state.** See D4.
- **A second `Effect` channel in `src/`.** See C1.
- **Custom `Msg` per route.** See A4.
