# Where Elm loses

Every other doc here argues what this stack guarantees. This one argues the
opposite: the costs, stated plainly, so that choosing Elm is a decision rather
than a default.

This repo's thesis (ADR 0019) is that discipline belongs in the typechecker. The
thesis is true **inside a program**. It is weakest **at the edges of a system**,
and that is where these costs live.

## The one structural cost

**A type cannot cross the network boundary.**

Cookout ships one `Order` type from Postgres through the server to React: one
definition, checked end to end. Here `Order` exists on the server, is serialised,
and is decoded again in `src/Domain/Order.elm`. The decoder is hand-written
trust, and it is the only place the two definitions are reconciled.

This is not a bug that a check fixes. It is the permanent price of full-stack
Elm, and it is the reason `src/Domain/` is fuzzed and contract-tested harder than
anything else in the repo. Every integration — auth, payments, any SDK — adds
another hand-written decode to that surface.

## Expressiveness gaps that are not purity wins

- **Effects are coarse.** `Cmd` is one opaque type. Effect-TS can type *which*
  errors and *which* dependencies per computation; Elm says "something IO-shaped
  happened" and stops. This is a real capability the language does not have, not
  a discipline this repo chose.
- **No ad-hoc polymorphism.** No typeclasses, so behaviour is passed as records.
  Fine at application scale; friction at library scale.
- **No higher-kinded types.** No generic `Decoder`-style abstraction. Every
  decoder is spelled out.

## Ecosystem and people

- **Small, volunteer-paced.** `elm/json` is frozen-good; the long tail is
  thinner than npm and answers arrive slower.
- **Thinner model prior.** Most models have read far more TypeScript than Elm.
  The compiler absorbs much of that (a hallucinated API fails to build), but not
  the design taste.
- **Thinner hiring pool.** A real cost for any team larger than one.

### Why a better language did not win

The uncomfortable question behind all of this: TEA is right, sound types are
right, and Effect UI — the most sophisticated agent-facing UI stack released this
quarter — is TEA with a runtime wrapper. So why is the ecosystem moving to a
library that re-implements Elm in TypeScript, rather than to Elm?

Measured, on 2026-12-12:

| Signal | Elm | TypeScript |
| --- | --- | --- |
| Packages | **3,054** on the official registry | ~3.5M on npm |
| Package releases per year | 1,669 (2020) → **866 (2024)**, roughly halved | not comparable, far larger |
| Discourse post views | 1.6M (2018) → **≈115k (2024)**, a tenth | — |
| Compiler GitHub stars | 7,938 | React alone: 252,544 |
| Version 0.19.1 held | Oct 2019 → Jul 2026 (**~7 years**) | continuous |

Four reasons, in order of how much they actually explain it:

1. **The distribution channel is npm, and Elm is not on it.** A frontend team
   adopts with `npm install`. Elm requires a compiler, a separate package
   registry, and a build step that is not Vite. Every adopter pays an
   integration tax before writing a line of code. Effect UI is a *package*; Elm
   is a *place you move to*.
2. **TypeScript got "good enough" for the 90% case.** This is the honest
   competitor, not React. Once `strict` TypeScript plus a linter covered most
   everyday safety, the marginal buyer for a sound language shrank to people who
   had already been burned — which is a small, self-selecting group.
3. **A closed compiler is a ceiling on extension.** No macros, no plugins, no
   refinement types, no verification hooks (Penner's point 8). The community
   cannot build the thing that would make Elm win the agentic era, so it builds
   it in TypeScript instead.
4. **Seven years without a release reads as abandonment, not stability.** The
   release cycle resumed in 2026 (0.19.2 July, 0.19.3 October, 0.19.4-beta
   December) — but a halved ecosystem is slow to turn, and network effects
   compound in the other direction.

**None of that is a statement about the language.** It is a statement about
distribution, complementarity, and a governance choice. Elm lost the race for
default, not the argument about design. The agentic era has now made the design
argument *more* relevant — and the response, Effect UI, is a partial
acknowledgement of it — while changing none of the distribution facts.

That is the honest answer to "why didn't it catch up": **it was never behind on
the thing you are pointing at.** It was behind on being installable by someone
who was not already convinced.

## Where this stack would lose outright

- A product whose value sits in a **heavily typed API edge** — payments,
  complex auth, SDK churn — spends its effort in the decoder layer, where the
  type system stops helping.
- **Heavy real-time or streaming** work fights `Cmd`/`Sub`'s coarseness.
- A team that needs to **hire quickly** in an existing TS pool.

## Why the choice still holds here

The repo is a skeleton for applications built largely by agents. There, the
decisive property is not expressiveness but **a surface an agent can hold whole
and cannot silently violate**: twenty modules, zero ports, exhaustive errors at
compile time, one canonical formatter, 62 tests that cannot drift from the types.

That is the trade. It is a good trade for this use, and it is not free. A reader
who cannot state the cost above has not understood the choice.

## See also

- [GUARANTEES.md](GUARANTEES.md) — what is enforced, and what is only claimed.
- [AGENT-STACKS.md](AGENT-STACKS.md) — why the Effect-TS stack solves a problem
  this one declines to have.
- [ADR 0019](adr/0019-compiler-proven-guarantees.md) — the thesis.
