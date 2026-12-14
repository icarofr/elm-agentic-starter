# What this repo actually guarantees

The honest accounting. Every guarantee names its **box**, and every Box 2 claim
names the **canary file that proves it fires**. `scripts/verify.janet` check 9
parses the `canary/…` paths out of this file and fails if one does not exist, so a
row cannot cite evidence that was deleted.

A guarantee listed without a box is a guarantee you are trusting.

## How to read a row

- **Box 3** — holds for *every* Elm program. Nothing to check; the compiler
  enforces it. This list is short on purpose.
- **Box 2** — checked. The check is *itself* checked: it fires on a canary, and
  removing the rule silences that canary specifically.
- **Box 1** — prose, convention, or review. **Not enforced.** Listed so an agent
  knows what it cannot rely on.

## Box 3: cannot be violated by writing code

| Guarantee | Mechanism |
| --- | --- |
| No `null`, no `undefined` | the language has no such value |
| No runtime exceptions **from the language** | no `throw`, and `Result` is the failure channel. This is the claim Robert Penner correctly attacked on 2026-12-12, so it is stated precisely rather than as "Elm programs never crash". Verified by hand on 0.19.3, `--optimize`: comparing two functions with `(==)` compiles, and at runtime `_Utils_eqHelp` calls `_Debug_crash(5)` and throws. A production build keeps that throw (`prod.js` case 5). So there are two holes, not one: `Debug.todo`, which `NoDebug.TodoOrToString` (Box 2, check 1) refuses, and **function equality, which no check here refuses** — see Box 1. Not a hole: a JS `throw` from a port or from `Debug.crash` cannot be written, and value comparisons are total. |
| Case analysis is total | a missing constructor branch is a compile error |
| A view cannot execute an effect | `view` returns rendered output; a `Cmd` *constructed* inside it is discarded on return, and there is no way to hand one to the runtime |
| An unexposed constructor cannot be forged | an opaque custom type's constructors are unreachable outside its module |
| Money is exact, and `Email` is verified | both are opaque types; only `fromString` produces an `Email`, and `Money` is integer cents behind an unexposed constructor |
| The layout shell holds no state and sends no messages | `Shared.Msg = Never` and `Shared.Model = ()` — `Never` has no value, so `update` cannot be called, and `()` has no fields to drift |

A route is *not* on this list. A route module **can** declare `type Msg = RouteMsg`
and it compiles — elm-pages' signatures do not forbid it. What makes a route
stateless here is `Factory.NoRouteState`, which is Box 2, below. Writing it as Box
3 would be the exact overstatement this file exists to prevent.

Note the `Email`/`Money` row: it is Box 3 *only because* the constructor is
unexposed. The moment `Email(..)` is exposed it becomes Box 1. The box belongs to
the arrangement, not to the type name — which is why `Factory.OpaqueDomain` exists
as a Box 2 backstop (see below).

## Box 2: checked, and the checks are checked

Each row's last column is a **canary path relative to `canary/`**. Gate check 9
asserts every one of them exists; check 3 asserts each rule fires on its canary
and stays silent on the recorded false-positive files.

| Guarantee | Why it is Box 2 and not Box 3 | Canary (`canary/src/…`) |
| --- | --- | --- |
| No `Msg` constructor carries a foreign custom type | Elm compiles `Msg = Kid Child.Msg`; flatness is a check | `Violations/Nesting.elm` |
| The same rule catches the **rename** case (`Action`, not `Msg`) | a payload by any other name is the same nesting | `Violations/Renamed.elm` |
| A domain payload is not treated as nesting | `SucceededSaveAccount Email` is data, not a child | `Allowed.elm` (false positive) |
| Rendering functions reach no transport module — transitively, and through aliases | the compiler lets a `view` call `Http.get` | `Violations/Render.elm` |
| Rendering-ness is structural (records, `Html`, elm-pages `View`) | a name list of rendered types cannot be complete | `Violations/Render.elm` |
| A callback record is **not** a rendering function | `SharedTemplate` holds `Cmd`-producing callbacks; misclassifying it flags viable boilerplate | `Allowed.elm` (false positive) |
| No raw `class`/`style` outside `Design.Tokens` | a typed `Tailwind` value makes a raw string unnecessary, not unrepresentable | `Violations/Style.elm` |
| The generic spelling `Attributes.attribute "style"` is caught too | banning `style` while allowing the generic constructor bans an import path, not a decision | `Violations/StyleGeneric.elm` |
| A raw attribute laundered through `Html.Attributes.map` is caught | `StyleLaunder` re-injects a whole `Html.Attribute`, so `style` can be smuggled that way | `Violations/StyleLaunder.elm` |
| Exactly one stylesheet exists, by name, and none is injected | a `.css` file is not Elm, so the AST rule cannot see it | gate check 11 |
| Every class list is written in a form the extractor reads | `List.map`, a parameter, or a spliced list all compile and extract nothing | `Violations/ClassComputed.elm` |
| Every class the app renders has an exact rule in the built CSS | a literal name (`Tw.raw "bg-missing"`) extracts but emits nothing | gate check 11b |
| `Tw.raw` is confined to `Design.Tokens`, with a budget | an unguarded escape hatch is hand-written CSS with extra steps | gate check 11c |
| Generated source directories exist before any check reads a file | a fresh clone does not compile; the gate would judge missing files | gate check 0 |
| Messages are past-tense facts | naming is a convention the compiler ignores | `Violations/Naming.elm` |
| Every `Msg` constructor is produced somewhere | `NoUnused` counts a `case` match as use | `Violations/Dead.elm` |
| A message that is produced and then discarded still escapes the dead-message rule | positional analysis, not flow analysis | `Violations/DeadButSent.elm` (recorded limit) |
| `src/` cannot import `app/Effect` | `Effect` is a framework seam, and a slice that speaks it has a second effect channel | `Violations/SecondEffect.elm` |
| A route module declares no `Msg`/`Model` custom type | an alias and a custom type both compile identically | `Route/Bad.elm` |
| A route using the sanctioned `type alias` spelling stays clean | rejecting the alias would push agents *toward* custom types | `Route/Good.elm` (false positive) |
| The layout shell cannot grow state or messages | `Shared.Msg = Never` / `Model = ()` makes it Box 3 *for the shell*; a second guard is unnecessary because the type has no values to declare | — (Box 3 row above) |
| A `Domain.*` custom type cannot expose its constructors | `exposing (Email(..))` is two characters and compiles | `Domain/Forgeable.elm` |
| A correctly opaque `Domain.*` module stays clean | a rule that fires on the right spelling gets suppressed | `Domain/Sealed.elm` (false positive) |
| Raw asset paths cannot bypass the 404 check | `Attr.src "/x.png"` is a plain `String` the check cannot see | `Violations/RawAsset.elm` |
| Route-like links and `UrlPath`-built assets stay clean | a rule that flags `/account` would be turned off wholesale | `AllowedAssets.elm` (false positive) |
| Every manifest rule is registered in `config` | a rule can be written and never wired | `elm-review --rules <id>` fails |
| **The generated entry point exists before anything is judged** | `.elm-pages/` is gitignored, so on a fresh clone `app/` looks unused and check 1 fails falsely | gate check 0 ran `elm-pages gen` |
| Removing any rule is loud, for the right reason | a check that only asks "did review fail?" passes on unrelated noise | removal is exercised per rule from `rule-registry.json` |
| A UI package cannot be added invisibly | `rendered-types.json` is a declaration, not a derivation | gate check 5 |
| Every direct dependency is triaged as a renderer or as `nonRendering` | an undeclared renderer is otherwise a silent hole | gate check 5 |
| No phantom renderer declarations | a declaration naming an absent package protects nothing | gate check 5 |
| Silencing cannot bypass the declared generated-output list | inline `ignoreErrorsForDirectories` and `ignoreErrorsForFiles` are other spellings | gate check 5 |
| A metadata asset cannot 404 | elm-pages does not resolve `og:image`; only a crawler sees it | gate check 6 |
| **The application itself passes every rule** | the rules could be proven on canaries and never applied to `src/` | gate check 1 |
| **`src/` and `app/` compile together** | `elm-review` parses, `elm-format` prints, `elm-test` compiles `tests/` — none compiles the generated entry point | gate check 7 |
| **A declared API route has a body on disk** | `preRender` with an empty list registers a pattern and writes no file | gate check 8 |
| **The client decodes exactly what the server encodes** | a contract tested only against a fixture round-trips through itself | `tests/ContractTest.elm` |
| **Each documented evasion actually fails the gate, for the stated reason** | a gate can be weakened into a green button; a pasted transcript cannot tell | `scripts/self-test.janet` (53 rows: 43 asserted to fail, 2 asserted to hold, 2 asserted to print an invariant, 3 asserted to turn the gate red on a user-visible break, 3 asserted to leave a correct tree green, run in CI); a row whose mutation changes no file is reported dead, not passed |
| **The add-a-page recipe still describes this tree** | a stale recipe is worse than none: it sends an agent confidently down a path that does not compile | `scripts/check-recipe.janet` (check 12) |
| **No explanatory comment survives, unless it is an ADR** | a comment is unchecked prose that drifts; Elm cannot reject one | `Violations/Comment.elm`; check 1 + check 13 |
| **The comment ratchet cannot drift ahead of reality** | a listed file whose comments are gone looks handled and is not | gate check 13, both directions |
| **Every doc pointer resolves** | a renamed file costs an agent a full exploration loop, and it then distrusts the whole doc | gate check 14 |
| **The glossary names every domain type** | a naming authority that is stale once is ignored thereafter | gate check 15 |
| **Every control's label is asserted by a test that reads it** | a control can be relabelled to promise something it does not do; `Factory.NoDeadMessage` only asks that its message is *produced* | gate check 22 derives each `Tokens.button`/`Tokens.link` label and requires it in a `Selector.text` assertion |

## Box 1: prose only, labelled honestly

This is the residue. An agent must not assume any of it is enforced.

- **Comparing two functions with `(==)` crashes a production build.** Measured on
  0.19.3, `--optimize`: `(\x -> x) == (\x -> x)` compiles with no diagnostic, and
  the emitted `_Utils_eqHelp` calls `_Debug_crash(5)` → `throw`. `compile` does
  reject `compare` on non-`comparable` types, so the *ordering* operators are
  safe; `(==)` is not. No rule here refuses it, and the compiler cannot be asked
  to. This is why the Box 3 row says "no runtime exceptions *from the language*"
  rather than "Elm programs never crash" — a distinction Robert Penner's critique
  forced, correctly.
- **Infinite loops and deep recursion.** Elm has no termination checking and no
  TCO guarantee across mutually recursive definitions; a stack overflow is a
  runtime exception the type system does not prevent. Rocq rejects a
  non-terminating proof for exactly this reason.

- **A bug that needs a sequence to appear.** `tests/SequenceTest.elm` drives
  ordered rounds, and the self-test harness plants a stale-error mutation the
  single-step suite cannot see. What is Box 1 is *coverage of sequences nobody
  wrote*: eleven tests cover the flows that exist, not every interleaving. The
  audit is worth keeping: before `SequenceTest`, **every test in `tests/` applied
  exactly one message**, and removing `error = Nothing` from the save-success
  branch left all 51 of them green while a user saw `boom` after saving
  successfully. The row that guards this is anchored to that one branch on
  purpose, and pins the failing test by name: an unanchored replacement also
  hits the type-into-draft branch, which a single-step test *does* cover, so the
  row passed without ever exercising the sequence suite
  ([ADR 0022](adr/0022-a-row-must-name-its-mutant.md)).

  **What the sequence suite is not:** a proof. It is example-based — eleven
  hand-written flows, each asserting one rendered outcome. It cannot state
  "sending a message always removes the draft"; it can only show that it did in
  the orders someone thought of. Robert Penner's point 5 is right that these are
  the interesting theorems, and right that Elm cannot express them as types.
  Nothing here closes that gap; it narrows it, and says so. A
  property test cannot see history and a single-step test cannot see order, so
  the gate was blind to the whole class.

- **A route's `update` staying a delegation.** `Factory.NoRouteState` catches a
  route-local `Msg` *type*. It does not catch a route whose `Msg` is an alias but
  whose `update` body is three hundred lines of real logic. Catching that needs
  reasoning about a function body's shape, and an "is it one expression"
  approximation rejects legitimate formatting. This is a review signal.
- **Prose matching code.** A sentence in an ADR or a doc can still go stale. The
  repo no longer keeps code comments at all (ADR 0014), which removes the largest
  surface where a stale sentence could hide next to the code it describes. Gate
  check 9 checks that cited canaries exist and check 14 that pointers resolve;
  neither can check that a sentence is still *true*.
- **A rendered string agreeing with the state behind it.** The part a check
  *can* reach is now reached: gate check 22 derives every control label and
  requires a `Selector.text` assertion naming it, so relabelling `Save` to
  `Delete account` fails by name. What remains Box 1 is the meaning — no check
  can tell that the text a branch renders is *true* of the model behind it. A
  `Factory.*` rule sees shapes, and Elm accepts any `String` a concatenation
  builds. Demonstrated live by making the bought summary report `1` forever:
  `elm-test` stayed at 43 passed and `verify` stayed green until the branch was
  asserted. The reachable substitute is a test per rendered branch that names
  the text; check 22 enforces that the test exists, not that the text is
  correct.
- **`ignoredDirectories` is a manual list, though silencing is structurally
  confined.** Application code cannot be silenced at all: check 5 refuses any
  entry inside a `source-directories` path unless named in `generatedOutput`,
  refuses `Rule.ignoreErrorsForFiles` outright, and requires
  `ignoreErrorsForDirectories` exactly once. Probed at all three spellings —
  `"src/Page"`, `"src"`, and `"app"` — and each is rejected by name, including
  the bare source root and the whole of `app/`. What remains is adding a *new*
  generated-looking directory and listing it — a visible diff in the one file
  whose job is being read.
- **`renderingPackages` triage can still be wrong in a direction this check
  cannot see.** Check 5 requires every direct dependency to be triaged, so an
  undeclared package is impossible; what it cannot verify is the *label*. This
  was a live bug: `dillonkearns/elm-form` sat in `nonRendering` while exposing
  `Form.renderHtml : … -> Html`, so a non-rendering function could have rendered
  and still been classified as non-rendering. It is now declared under `html`.
  The remaining risk is the same shape: a package labelled `nonRendering` that
  does render. Only a reviewer reading the package's exposed types catches it.
- **State does not survive navigation.** Every route re-initialises the whole app
  model from `init`; `Shared.Model` is `()`, so there is nowhere else to put it.
  Anything that must persist belongs in the URL or in a backend. This is a
  property of the shape, not a check.
- **URL construction goes through `Design.Tokens.link`.** Nothing enforces it.
  `Html.a` takes a plain `String` href, and `Factory.NoRawAssetPath` fires only
  on asset-shaped literals (`/x.png`), so `[ Attr.href "/order/1" ]` written
  directly in a page compiles clean. An earlier version of the `link` doc claimed the rule
  refused it; it does not. The gap is tracked as
  `.scratch/docs-quality/issues/15-navigation-urls.md`, so it is a known decision
  point rather than a sentence next to the code that reads as settled.
- **A second domain module under a non-`Domain.` name can expose a constructor.**
  `Factory.OpaqueDomain` keys on the `Domain.` prefix because that is the declared
  home for the pattern. A repo-wide "every single-argument custom type is opaque"
  rule would false-positive on unions and state machines.

## Where the gate is weakest

Stated plainly, because a gate with unexamined gaps is worse than a smaller gate
with known ones.

1. **`NoChildMessage` treats an allowlisted payload as data.** The allowlist is
   the escape hatch, and adding to it is a one-line diff. That is deliberate: the
   alternative was a name heuristic that `Page.Kid.Action` walked through. A
   reviewer seeing `+ "Some.Type"` in `allowedPayloads` can ask the right
   question; a reviewer seeing nothing cannot.
2. **`NoDeadMessage` is positional, not flow-sensitive.** It requires a
   constructor to be an *argument* of some expression and refuses to count one
   sitting in a `List Msg` literal — a real bypass (`ghostList = [ ClickedGhost ]`,
   rendered via `List.length`). What it still cannot see: a constructor handed to
   a function that discards it (`ignore ClickedGhost`). Catching that needs
   data-flow analysis across calls. The rule narrows the hole to "produced and
   then thrown away", which is an unusual thing for an agent to write; "declared
   and never sent" was the common one. The limit is *recorded* rather than
   rhetorical: `Violations/DeadButSent.elm` is in the registry's `knownLimit`, and
   the gate fails if the rule ever starts firing on it (that would mean the
   limitation note is stale).
3. **The build check catches type errors, not behaviour.** Check 7 proves the
   program compiles; it does not prove a click does the right thing. That is what
   `tests/ViewTest.elm` and `tests/UpdateTest.elm` are for, and they are run by
   check 10 — but a *new* page ships untested unless its author writes a test.
   `elm-program-test` is wired precisely so that writing one is cheap.
4. **The API check proves a body exists and parses as JSON.** It does not prove
   the shape is what the client expects. `tests/ContractTest.elm` does, by
   encoding with the server's encoder and decoding with the client's decoder —
   the strongest check available without a network.

All four are weaknesses in Box 2 checks, which is exactly where they should be:
visible, enumerable, and fixable by writing a better rule.

## How the gate's own claims are kept honest

Two artifacts exist only to stop this file from becoming prose:

- `scripts/self-test.janet` applies every documented evasion to a throwaway copy and
  asserts `verify.janet` fails **for the stated reason**. A check that stops asking
  its question makes its row fail, so the table cannot rot silently.
- `scripts/lint-config-guard.janet` compares the guard surface against the merge base
  and requires a `Lint-approved-by:` trailer for any loosening. The state checks
  know the silences they were written for; this catches the ones they were not.

Neither is run by `verify.janet`: both need a clean tree (self-test) or git history
(guard), and a guard that fires on a human's scratch branch teaches people to
bypass it. They run in CI, where those preconditions hold.

## Trusted: what the machine assumed

Every claim above is a claim about the **Elm program**. None of them is a claim
about the machine that runs it. This section is the bottom of the evidence chain,
and it exists because a Box 3 row read alone implies a longer chain than is real
([ADR 0023](adr/0023-name-what-you-trust.md)).

| Trusted, and not checked by anything here | Consequence if it is wrong |
| --- | --- |
| **The Elm compiler** — hand-written, unaudited, not itself proved correct | a Box 3 row becomes false for the whole program at once. There is no check that can catch this from inside the language. |
| **The JavaScript engine** — unverified | any behaviour, including a violated purity assumption, is possible below the generated code |
| **`elm-test` and `elm-review`** — the judges of Box 2 | a row would pass because the judge is wrong, not because the code is right. `scripts/self-test.janet` mitigates the *rules*, not the runner |
| **`npx`-fetched tooling** — resolved from the network at gate time | a supply-chain compromise in a dev dependency is outside every check that runs after it |
| **The `--optimize` output** | the one measured hole is function equality: `_Utils_eqHelp` calls `_Debug_crash(5)`, and the throw survives optimization. See Box 1 |

Two things this section is **not**:

- It is not a reason to trust less in Box 3. It is the reason Box 3 is stated
  about *source* rather than about reality. A proved-correct compiler would be a
  stronger claim and does not exist for Elm.
- It is not a gap a check can close from inside this repo. The one partial
  mitigation available — pinning the toolchain by content hash and running the
  gate offline — is not implemented, and claiming it without doing it is the
  failure mode this file is written to prevent.

The useful comparison is CleverLang, which generates this list per build with
`clever trust` and ends it at the C compiler, the linker and the CPU. That is
better, because a generated list cannot drift from what was actually assumed.
This one is hand-written, so read it as a statement of intent that a reader
should verify rather than a report that cannot lie.

**Predictions, not proofs.** A Box 3 row says "the source cannot express this
mistake". It does not say "you will not observe the mistake". Those are different
claims, and only the first one is true here.
