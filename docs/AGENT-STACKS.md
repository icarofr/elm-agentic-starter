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

## What was not adopted, and why

- **Effect + Effect-Traits** — 44 Markdown rules for writing Effect code
  (`Effect.gen`, tagged errors, `Option` not `undefined`). Every rule listed maps
  to something Elm's compiler already refuses to let you write. Adopting this
  means adopting the host language too.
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
