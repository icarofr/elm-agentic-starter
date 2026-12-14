# Compared with the agent-language movement

Two artefacts prompted this: a Twitter thread recommending a TypeScript agent
stack (Effect + Traits + alchemy + tear + ultracite + `AGENTS.md` + skills), and
`agentlanguages.dev`, a community catalogue of 69 languages designed for AI
agents to author code.

The question was whether that represents a better agentic stack than the one
here. The short answer: **no, but it contained one idea this repo lacked, and
that idea is now adopted.**

## The catalogue does not contain Elm

`agentlanguages.dev` tracks 69 languages as of 2026-12-07. Search its
`llms-full.txt` (605 KB, every entry) for "Elm" and the count is **zero**. Search
for "exhaustive" and the count is **zero**.

That is not an oversight by the catalogue. Its inclusion bar is *design intent*:
a language qualifies if its syntax, semantics, or runtime are deliberately shaped
around an agent as primary author. Elm was designed in 2012 for humans writing
front-end UIs, and nobody is claiming otherwise. It is simply not in the
category.

What matters is *why* the category exists. Read the three camps:

| Camp | The claim | What Elm already does |
| --- | --- | --- |
| Syntactic | models trip on ambiguous syntax, so strip it | one module system, no inheritance, no operator overloading, `elm-format` is canonical so there is nothing to argue about |
| Verification | the model does not need to be right, it needs to be checkable | exhaustiveness checking on `case` is the origin of this idea; "effect rows" in the catalogue's sense are `Cmd`/`Sub`; `Never` is a type with no constructors |
| Orchestration | it is a coordination problem, not a language one | not a language feature at all, and this repo answers it with `AGENTS.md` as a router |

The catalogue's own vocabulary for the verification camp — 32 mentions of "effect
row", 19 of "exhaustive" — is describing, in new languages, properties Elm has
shipped in a production compiler since 2012, without a research paper.

**A language that has to declare its effect rows in every signature is a language
whose compiler cannot infer them.** In Elm, purity is not a row you write; it is
the reason a `view` cannot call `Http.get` at all, which is why
`Factory.NoRenderEffect` is a rule about a shape that TypeScript needs a
convention to avoid.

That is the honest structural point: those 69 languages are mostly attempts to
retrofit onto JS/Python/Rust what a pure, total, exhaustively-checked language
gives for free. Choosing Elm is not "barking up the wrong tree"; it is declining
to rebuild the tree in the yard.

## The one thing the stack had that this repo lacked

Not a language. A testing idea.

`tear` (anomalyco, 1434 stars) states its dividing line plainly:

> If you can say what's right **for one input without knowing any history**, write
> a property test. If the right answer depends on **what happened before**, write a
> model test — seeded sequences of actions against the real code, shrunk to a
> minimal case.

Audited against this repo: **all 50 tests in `tests/` were single-step.** Every
one sent exactly one message and asserted the result. `DomainTest` fuzzes inputs,
which is the property half, but nothing drove a *sequence*.

That is a real hole, and it was demonstrably load-bearing. This mutation was
planted in `src/Page/Account.elm`:

```elm
SucceededSaveAccount email ->
    ( withAccount model
        (\account -> { account | email = Just email, draft = "" })
    , Cmd.none
    )
```

`error = Nothing` removed from the success branch. Consequences:

| Suite | Verdict |
| --- | --- |
| 50 single-step tests | **all pass** — the field is only wrong if a failure preceded the success |
| New sequence suite | **fails**: `a failed save, a successful save and a sign-out leave no error on screen` |

A user who types an invalid address, fixes it, saves, and signs out sees `boom`
still on screen. Fifty tests could not see it because none of them ever took two
steps.

This is the same defect class as the `ClickedCheckout` button from ADR 0020, one
level down: a green gate over a wrong product, because the *shape* of the check
could not express the failure.

## What was adopted

`tests/SequenceTest.elm`, eleven tests, no new dependency. The suite drives
`Update.update` through ordered rounds and asserts on rendered text, not only on
model fields, because a stale field nobody renders is not a defect.

Coarser than `tear`: no shrinking, no replay tokens, no concurrency scheduling, no
model-based generation. What it has that a `tear` port would not is the rest of
this gate — `elm-test` runs it, check 22 can see its labels, and the compiler
removes the concurrency class entirely, because an Elm update function cannot
race with itself.

A `run_user_break` row now plants the stale-error mutation and requires
`elm-test failed`, so the sequence suite cannot be quietly deleted.

## The strongest artefact in the thread: 44 traits

`devinjameson/effect-traits` is the best thing in that list, and it is worth
mapping rather than dismissing. It is 44 Markdown files in `.agents/traits/`, one
coding preference each. Classified by what this repo already does with the same
concern:

| What the trait is actually about | Count | Where it goes here |
| --- | --- | --- |
| Effect-specific mechanics (`Effect.gen`, `yield*`, `Option`/`Either` combinators, tagged errors, array helpers) | 9 | no analogue; nothing to port |
| Plain naming and layout taste (name options by purpose, separate top-level definitions, split components by role, name test harnesses by kind) | 18 | prose convention, same as theirs — `docs/coding-standards.md` covers the Elm spelling |
| Already guaranteed by the language, so no rule can be written because the violation cannot be typed | 6 | `dispatch-unions-exhaustively` = `case`; `represent-missing-lookups-explicitly` = no `null`; `keep-predicates-pure`, `read-time-and-randomness-through-effect` = Box 3 |
| Already enforced by a check here | 5 | `name-ui-messages-as-facts` = `Factory.MessageNaming`; `model-exclusive-phases-as-variants` = D4/`RemoteData`; `declare-each-list-once` = `rule-registry.json` + the derived export lists |
| Effect or Effect-UI plumbing with no Elm meaning | 3 | n/a |
| Elm makes the shape impossible or unnecessary | 3 | no ternary; constructors are global; modules auto-qualify |

Zero of the 44 are a gap. That is not because they are bad — they are good, and
several (`name-ui-messages-as-facts`, `model-exclusive-phases-as-variants`) are
ideas this repo already implemented independently. It is because a trait list is
what you write when the compiler will not hold the line for you.

The structural difference is worth stating plainly: **a trait is prose an agent
may or may not obey. A rule is a build that fails.** Their README concedes this —
it says a rule renamed in `.agents/traits/` must update a line in `README.md` in
the same commit, which is a convention. This repo's equivalent list
(`review/rule-registry.json`) is read by the gate, and a rule module that is not
registered fails check 2.

## What was not adopted, and why

- **Effect** — the runtime the traits are written for. It exists to make
  TypeScript total: typed errors, no thrown exceptions, explicit dependencies.
  Adopting it means adopting TypeScript, and the reason to adopt it is the reason
  not to need it here.
- **Effect-Traits** — mapped above. Zero gaps, because a trait list substitutes
  for a compiler that will not enforce the list.
- **alchemy, ultracite, oxlint, tsrs, effect-lsp** — a TypeScript toolchain. One
  `elm-review` over `src/` and `app/` replaces the class; note the repo's own
  `docs/COMPARISON.md` already scores zero-findings *ahead* of cookout's baseline.
- **`AGENTS.md` as a flat rule dump** — this repo already ships `AGENTS.md` as a
  **router** ("read this doc for this decision"), which is strictly better than a
  44-item list for an agent with a context budget, and it is why the file is 65
  lines instead of 400. `effect-traits` is the flat-list shape; it also drifts
  (its own README says a renamed rule must update a line in the same commit — a
  convention, not a check).
- **Skills as the instruction layer** — `.claude/skills/` is already here; nothing
  in the thread is a better version of it.

## Verdict

| Question | Answer |
| --- | --- |
| Is the Twitter stack a better *agentic stack*? | No. It is the best available answer to "the language fights back". This one removes the fight instead of managing it. |
| Does the catalogue obviate Elm? | No. Elm is absent because it predates the category, not because it loses on the category's own criteria — which it satisfies in Box 3, enforced by the compiler. |
| Was anything there worth taking? | Yes, one thing: **sequence testing**, and it found a user-visible bug on the first run. |
| Are we barking up an old tree? | No — but for a reason worth stating: the new trees are mostly being grown so that *non-Elm* languages can behave like this one. |

Where this repo is honestly behind the thread's stack: browser-level end-to-end
tests (see `docs/COMPARISON.md`), and the absence of shrinking/replay in the
sequence suite. Both are recorded rather than argued away.

## The strongest objection, and why it is right

On 2026-12-12 Robert Penner argued that Elm "is missing the moment", and that
"the future belongs to languages that bridge agents with human intent via formal
verification and intuitive semantics". It is the best version of the case
against this repo, so it deserves a real answer rather than a restatement of the
verdict above.

**Where it is correct.** Elm's guarantees are *soundness*-shaped: a well-typed
program does not go wrong. They are not *specification*-shaped: they say nothing
about whether the program does the right thing. `Cmd` does not carry a response
type, so a defect at an integration boundary typechecks — see
[WHY-NOT-ELM.md](WHY-NOT-ELM.md). A tool that checks intent against code would
catch that class today. This repo catches some of it with a custom check
(`scripts/verify.janet` check 8) and catches almost none of it by default.

**Where it is not.** The argument leans on Elm being stalled. It is not:

| Signal | Date | What it shows |
| --- | --- | --- |
| 0.19.2, 0.19.3 | Jul, Oct 2026 | a resumed release cycle after five quiet years |
| 0.19.4-beta | 3 Dec 2026 | compile time on an 850k-line app: 2.840s → 1.890s |
| Effect UI, public preview | 26 Nov 2026 | the Elm Architecture, shipped for TypeScript |

That last row is the objection answering itself. Effect UI's own description:
"a frontend library built on Effect **and the Elm Architecture** … Each Component
has its own Model, Messages, `update` and `view`. … If you also use Effect on the
server, the same programming model carries across the whole stack."

So the most sophisticated agent-facing UI stack released this quarter is an
implementation of the thing this repo is written in. The `.model / .update /
.view` split, messages as data, effects as values — that is TEA, and it is TEA
because nothing better has been found in fifteen years. What Effect UI adds is
real and is not nothing: a runtime typed effect system, DevTools with time travel
and an MCP server for agents, a host abstraction spanning DOM/terminal/native,
and a typed router. Those are genuine advantages, and two of them (agent-readable
runtime state, multi-host) have no Elm equivalent here.

**What that implies for the decision.** "Missing the moment" conflates *the
language* with *the tooling ecosystem*. The moment is real; it is being built on
Elm's ideas, in a language that needs a library to express them. The honest
reading is not "Elm loses" but "Elm is the substrate these tools are
re-deriving, and it has no runtime to instrument". That is a *tooling* gap, not
a semantics gap, and it is closeable in principle — Elm's purity makes an
equivalent DevTools protocol cheap, because every transition is already a pure
function over a serialisable model.

The claim worth rejecting outright is that correctness "requires superpowered
types far beyond what Elm can provide". Penner's own framing points the other
way: if the goal is *all programs ever written are correct*, the free proofs are
the ones a language author gives you, and that is exactly the trade this repo
makes. What Elm cannot do is prove properties *specific to an email inbox* — and
neither can a type-directed agent tool, which is why every stack in this document
still ends up writing tests.

### His eight points, scored against this repo

The follow-up thread is stronger than the original tweet, because it argues
specifics. Each point is scored for *this repository*, not for Elm in the
abstract.

| # | His claim | Verdict here |
| --- | --- | --- |
| 2 | Soundness is not correctness; "never crash" oversells | **Right, and it hit a real sentence.** `docs/GUARANTEES.md` said "No runtime exceptions" as a Box 3 guarantee. Function equality throws in an `--optimize` build — measured, not argued — and is now Box 1 with the reproduction. Infinite loops are a second hole; Elm has no termination checking. |
| 2 | Soundness does not cover value-dependent or temporal constraints | **Right, and it is why `Box 1` exists.** "Non-negative balance", "no error shown after a success", "an order is bought once per click" are all Box 1 here. `Domain.Money` and the sequence suite cover *some* of them; the doc says which and marks the rest. |
| 3 | Testing and proving do not split cleanly; proving finds bugs | **Agreed, no defence offered.** This repo's own evidence is the same: writing a sequence assertion found a user-visible bug that 51 passing tests missed. |
| 4 | "Proof by contradiction" misnames falsification | **Right on the terminology, and this repo does not claim otherwise.** A passing suite here is a record of surviving falsification attempts, not a proof — which is why `tests/SequenceTest.elm` exists as a *separate* shape rather than a bigger single-step suite. ADR 0021 states the surviving-suite position, but its "50 tests" count was wrong (the suites held 48 at the time); that is now appended to ADR 0021 as a correction. |
| 5 | An inbox has real theorems; his examples are exactly state transitions | **Right, and this is the sharpest point against Elm.** "Sending removes the draft" is a temporal invariant. Elm cannot state it in a type. This repo answers with `tests/SequenceTest.elm` — an *example-based substitute*, not a proof, and it is now labelled that way in `docs/GUARANTEES.md` rather than left to sound stronger than it is. |
| 6 | Lean/Rocq are not "Elm with fancier types" | **Conceded.** Dependent types, termination checking, and a small trusted kernel are different machinery. The essay's line is a rhetorical shortcut; the tank/Civic analogy is fair. |
| 7 | 2012-era difficulty is stale, and AI pairs well with proof checkers | **Right, and it is the strongest pro-AI argument in the thread.** A proof checker gives an agent a hard, local, cheap-to-evaluate signal — which is the same property this repo exploits by making `verify.janet` fail closed. The difference is that a checker validates *specifications*, and the spec is the part no tool here can supply. |
| 8 | A closed compiler blocks contracts, refinement types, verification hooks | **Right, and it is a real ceiling.** No refinement types means `Email` is opaque-by-convention rather than `{ s : String | isEmail s }`. |

Two of these are not arguable and were fixed in the docs rather than rebutted:
the crash claim in point 2, and the labelling of the sequence suite in point 5.

What survives in Elm's favour is narrower than "proofs for free" suggests. The
honest statement is: **the compiler removes entire bug classes for every program,
and says nothing about whether your program is the one you wanted.** That is
exactly the split `Box 3` versus `Box 1` draws here, and it is why this repo
spends its effort on the Box 1 boundary — checks, sequences, contracts — instead
of claiming the compiler already covered it.

The one point where the thread does not land: "the future belongs to languages
that bridge agents and human intent via formal verification". Bridging intent is
a *specification* problem, and specifications are still written by people. What
an agent can do is grind a proof once the Theorem is stated — which is Penner's
own point 7, and it argues for agents in verification, not for a verdict on Elm.

## CleverLang and Bend2: what Penner points at

Asked what "seizing the moment" looks like, the answer was two languages. Both are
real, both shipped in 2026, and both are worth knowing. Neither is an answer to
the question the thread started from, which was how agents should write **UI**.

| | CleverLang 0.1 | Bend 2.0.41 |
| --- | --- | --- |
| Domain | systems language, a C replacement | parallel compute, CPU/GPU kernels |
| Core idea | a `law` beside a function, proved for **every** input, or the exact counterexample returned | dependent types; `law` + a `def` that proves it, checked before execution |
| Maturity | beta, Dec 2026; no package registry yet | beta; 1,489 packages, but one publisher owns half and many are sourceless |
| Absent | registry, incremental adoption | formatter, test runner, debugger, profiler, REPL; no `F64`, no mutual recursion, 247-word call limit |
| UI story | none | none |

### The one idea worth taking is `clever trust`

CleverLang prints, per build, an itemised report: what is `proven` (and by which
kernel), what is `checked` (remaining trap sites, by reason), what is `tested`
(unproven passes, differentially), what is `assumed` (`extern` C, `unsafe`,
unproven laws), and what is `trusted` (Lean kernel, C compiler, linker, CPU).

That is **this repo's three boxes, generated instead of written by hand.** Box 1 /
Box 2 / Box 3 is the same taxonomy — enforced / checked / claimed — and
`docs/GUARANTEES.md` is the manual report. CleverLang makes the question the
compiler answers, so it cannot drift. That is a genuinely better arrangement than
this repo's, for the checks this repo has.

It also names the thing this repo leaves implicit: **listing what you still have
to trust is part of the proof.** `clever trust` ends with the C compiler, the
linker and the CPU. This repo's Box 3 rows do not say "the Elm compiler is
trusted, and it is a compiler written by hand". ADR 0023 adds that.

### Why neither is the bet to make

**CleverLang** is honest that it is not production-ready: 0.1 beta, small
ecosystem, no registry. Its `law` model fits pure integer and bitwise code —
parsers, codecs, crypto, buffers. It has no story for a UI, a route, a form, or a
rendered control, which is the entire surface this repo is about.

**Bend2** is the cautionary one. Its own documentation states:

> Outside the kernel, the compiler is 99% AI-written and unaudited, so a compiler
> bug can still miscompile a proved source program.

and

> Bend's default checker (`bend.ts`) is unverified. Running `bend --verdict`
> rechecks proofs with a small kernel … However, the elaboration pass from source
> into that kernel is unproved.

That disclosure is admirable and it is disqualifying as a bedrock: the proof is
only as strong as the elaboration pass that carries your source into the kernel,
and that pass is unproved. A "proven" Bend law therefore rests on an unaudited
AI-written compiler — which is the exact trust shape this repo exists to avoid.

### What that says about the original claim

Penner's thread was about UI architecture: TEA versus Effect UI, verification
versus soundness. His answer to "what does seizing the moment look like" points
at a **systems language** and a **GPU language**. Both are interesting; neither
addresses the problem the thread was arguing about.

The honest reading is that the thread's real subject — how an agent writes a UI
whose correctness is checkable — has one shipped answer in 2026 and it is called
Effect UI, which is TEA in TypeScript. The two named languages are answers to
different questions: how to write verified *kernels*, and how to write verified
*systems code*. Those are good questions. They are not this one.

### Taken, and refused

| Idea | Verdict |
| --- | --- |
| `clever trust`-style per-build report of proven / checked / tested / assumed / trusted | **Taken** — ADR 0023. `GUARANTEES.md` is the static version; the gap is that it is hand-written. |
| A `law` next to a function with the breaking input returned | **Refused for now** — no Elm equivalent exists, and the Box 1 residue is genuinely smaller here because the compiler already refuses the shapes a law would state. Recorded as a real gap, not a win. |
| Capability budgets (`caps = []`) on dependencies as a build error | **Partially taken** — check 5 already forces every direct dependency to be triaged; what it does not do is bound what the package may *do*. Elm packages cannot contain JS or ports, so the risk class is largely absent. |
| `Secret` types for constant-time code | **N/A** — no crypto surface here. |
| Dependent types | **Refused** — this is the real cost in `docs/WHY-NOT-ELM.md`, not something a check can substitute for. |
