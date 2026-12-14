# Where Rust loses

The counterpart to [`WHY-NOT-ELM.md`](WHY-NOT-ELM.md). That page argues what this
stack costs. This one records what the strongest alternative actually measured,
so that "we chose Elm" stays a decision instead of a habit.

**Date:** 2026-12-14. Every number below was produced on this machine, on that
date, by running the toolchain. Anything not measured is marked *prose*.

Reference points: `leptos 0.9.0-rc2`, `laravel-rust 0.3.0`,
`laravel/rust-framework @ main` (pushed 2026-12-14), `rustc 1.100.1`.
This repo at `4016316`, `scripts/verify.janet` green in 19.2s.

## The two candidates, and why only one is serious

| | `laravel/rust-framework` | `bowerbird-si/laravel-rust-leptos` |
| --- | --- | --- |
| Owner | **Official Laravel org**, MIT | one person |
| Created | 2026-10-05 | **2026-12-08** |
| Stars / downloads | 1,342 / 219,587 | 0 / **9** |
| Leptos | **0 mentions** | 0.8 (current: 0.9-rc2) |
| Status | "Laravel, reimagined in Rust" | "alpha… not affiliated with Laravel" |

The official stack ships **Inertia → React/Vue/Svelte**. Leptos is not part of
it. So the choice is really:

- **Leptos + Laravel Rust** — the frontend we want, bolted on via a crate with
  nine downloads.
- **Rust + React** — first-party, but untyped React in the view layer, which is
  the exact Box 1 half this repo's rules exist to delete.

Its seam is a **crate**; ours is an **SDL file we diff and generate from offline**.
For a factory, seams must be diffable.

## Measured: what Leptos checks, and what it does not

| Probe | Leptos 0.9.0-rc2 | this repo |
| --- | --- | --- |
| Effect inside a view (`std::fs::read_to_string` in a reactive closure) | **compiles clean, ssr *and* wasm32** | `Factory.NoRenderEffect` fails, names the function |
| Unreferenced `#[component]` | **no `dead_code` warning** | `NoUnused` fails |
| Plain unused `fn` (control) | warns correctly | — |
| Forged domain value across a module boundary | `E0603` — holds | unexposed constructor — holds |
| Cold build, 20 components | 16.8s / 460 crates | full gate 19.2s |
| Single-file edit → diagnostics | **0.18–0.21s** | ~19s warm |
| Struct field rename, 6 call sites | all 6 reported in one 0.23s compile | compiler reports all |

The first two rows are the whole argument. They are not a maturity gap:

- **Elm views are data.** `view : Model -> Html Msg` is a value, so
  `NoRenderEffect` can walk it and ask questions. 456 lines, and it fires.
- **Leptos views are behaviour.** `view! { .. }` expands to a `FnMut` driving an
  instruction stream against `tachys::Renderer`. The tree you would inspect does
  not survive compilation. There is no `elm-review` here; you would need
  `dylint` (healthy: 6.6.0) against rustc internals, checking macro output,
  re-verified per compiler bump.

The `dead_code` hole was confirmed directly: `#[component] fn Orphan()` generates
**no** warning, while an identical plain `fn plain_orphan()` warns. The macro
blinds the lint. An agent deletes a `<Cell/>` from a view, leaves the component
in place, and nothing complains.

## Measured: where Leptos is genuinely ahead

1. **`#[server]` is a compile-time seam Elm cannot express.** A body containing
   `std::fs::read_to_string` compiles for `wasm32` because the body is `cfg`'d
   out of the client build. That is stronger than an offline SDL gate. *This is
   the one finding that should reopen the decision if our wire seam starts to
   leak.*
2. **The edit loop is ~100x faster.** 0.18s versus ~19s. Real, but earned by
   checking less, not by checking better.
3. **Fine-grained reactivity** is the correct model for large, frequently
   updating UIs. Irrelevant at our current app sizes.

## The correction: Rust does have an Ash analogue

Earlier drafts claimed Rust authz must degenerate to `if user.role == Admin`.
That is false as of `laravel-rust 0.3`. There is a `#[policy]` macro:

```rust
user.authorize(PostPolicy::update, &post).await?;
```

Ability names are type-checked (misspellings and wrong model types fail the
build), guests auto-deny without running the method, `before` grants admins,
`Access::deny("…")` produces a 403 with a message. This invalidates the strongest
argument against Rust and it is recorded here so the position is not restated
from memory.

**What it still lacks** is Ash's property of compiling policies into the *query*.
Ash filters reads: an agent that writes the wrong filter still gets the right
rows. Laravel Rust hands you a compile-checked *decision* that you must remember
to ask for. Scopes exist and are reusable, but attaching one is the author's job,
so a handler that builds `Post::query()` and never authorizes is unchecked.

## The benchmarks, and what they do not say

`@entrapther`, 2026-12-04. Self-reported, unusually forthright — he publishes the
rows that undercut his own thesis.

| Workload | Go | Rust | |
| --- | --- | --- | --- |
| Paginated read | **14,437 RPS** | 11,963 RPS | Go +21% |
| Create task | 2,917 RPS | **13,950 RPS** | Rust 4.8x |
| SSR, 200 rows, p50 | Inertia 1.17ms | **Leptos 0.26ms** | 4.0x |

"Numbers started flying" is doing work the table does not support: on JSON reads
Go wins. The real split is **Go reads, Rust writes**.

The architectural claim behind it is real: the Leptos route **never starts or
calls V8**, so isolate teardown does not exist for it. The tell is his own
footnote — *"the Inertia run had one 5s outlier, matching the framework's SSR
timeout"* — which is an operational failure mode, not noise. In-process SSR has
no sidecar to wedge. Price: +55 KiB on a 129 MB binary.

Why it does not move this repo: these measure throughput, and we serve personal
apps to single-digit users. The one factory-relevant consequence is that cheap
SSR makes **islands mode** viable — pages with no client runtime at all, so no
client-runtime bugs. Elm already gets this via pre-rendering, and our dynamic
per-user pages cannot be pre-rendered, so the advantage is narrower than it looks.

Caveat worth keeping: `RSS after run` for Leptos is reported as **−74 MB**, which
cannot be V8 teardown because Leptos never starts V8. The 3x memory claim is
directionally plausible and numerically soft.

## Verdict, and the trigger that would change it

Leptos is the better language and the worse factory. It raises the Box 3 floor
(memory, ownership, exhaustive matching) and empties the Box 2 floor (pure
render, dead code, declarative authz). Our criterion is *fewest guarantees that
depend on an agent behaving*, and this trades in the wrong direction.

The guarantees gained are ones our Elm code cannot violate anyway — it has no
memory model. The guarantees lost are the ones the factory is built around.

Reopen if any of these become true:

- the Elm↔Ash wire seam starts leaking **despite** the offline SDL gate
  (this is the `#[server]` finding, the strongest pro-Rust evidence we have);
- the bowerbird adapter gains CI, a second maintainer, and Leptos 0.9;
- Laravel ships a first-party typed Rust frontend;
- we need real-time or large-dataset UI where virtual DOM becomes the bottleneck.

## Addendum: the one-BEAM, N-SQLite plan (measured 2026-12-14)

A separate question arrived the same day: *can one BEAM host every app, each with
its own SQLite file, isolated by prefixed domains (`WordleTrackerApi`,
`NotesApi`, …)?* Tested on `ash 3.42`, `ash_sqlite 0.3.1`, `ecto_sqlite3 0.27`,
`boundary 0.12`, Elixir 1.20.5.

**It works, and the isolation is physical when it is per-app repos.**

| Probe | Result |
| --- | --- |
| Two domains, two repos, one BEAM | works; `mix ecto.migrate -r Ashmulti.NotesRepo` each |
| `ashmulti.db` tables | `games`, `notes`, `schema_migrations` |
| `notes.db` tables | `notes`, `schema_migrations` |
| Query `games` from the notes repo | `Exqlite.Error` — **physically absent** |
| Cross-domain read via a foreign id | returns `[]`, not an error — **silent** |
| `Ash.Domain.Info.resources/1` | per-domain lists, correct |
| Three apps in one BEAM | all three domains registered, one VM |

### The finding that matters: `boundary` cannot see the cross-app reach

An agent on app two writing this **compiles, and returns app one's rows**:

```elixir
Ashmulti.WordleTracker.Api.Game          # underscore, not dot
|> Ash.Query.filter(word == "crane")
|> Ash.read!()                            # ⇒ one row from another app
```

`boundary` reports `forbidden reference to Ash` and hundreds of `Spark.*`
warnings under `type: :strict`, but **not** this. The rule, confirmed by
ablation: Boundary checks **module-as-function-call** (`Mod.fun()`). Ash passes
the *resource module as an atom* into `Ash.Query`/`Ash.read!`, and that shape is
invisible to it. Exporting the domain does not help either — `exports: [Api]`
made the reach *legal*.

`boundary` violations are also **warnings**, so they need
`mix compile --warnings-as-errors` to become gates.

### What actually isolates

An **umbrella with one OTP app per backend**, dependency declared in `mix.exs`:

```
mix compile                    → warning: Wordle.Secret is undefined (module not available)
mix compile --warnings-as-errors → Compilation failed
Code.ensure_loaded?(Wordle.Secret) from notes → false
Application.spec(:wordle)                      → nil
```

Missing deps are a *compile* error and the module is genuinely absent from a
notes-only release. That is the shape that survives an agent with a plausible
idea, not a prefixed namespace.

### SQLite caveat, not measured but structural

`ash_sqlite` is 28 releases against `ash_postgres`'s 423 — a different maturity
tier. WAL gives one writer per file; write-heavy concurrency is where it will
hurt. `picosat_elixir` is still required, and a missing solver fails **at
runtime, not compile time** — the same trap already noted in `BLUEPRINT.md`.

### Verdict

One BEAM is fine. **One SQLite file per app is fine.** One *namespace* is not
isolation, because the resource module is the thing that travels and nothing
checks where it came from.

If the plan is kept, the gate is: **one OTP app per backend, declared deps only,
`--warnings-as-errors` on, and a canary module that tries the forbidden reach and
is asserted to fail.** A canary is the only thing that proves the check still
fires after an Ash upgrade — the same discipline as `scripts/self-test.janet`.

## One open number

**Can a forgotten `authorize` call be caught mechanically?** If a
`cargo clippy`-style lint can prove every handler that touches a policy-bearing
model calls it, the remaining authz gap mostly closes and the revisit becomes a
scheduling question rather than an architectural one. Not yet tested.
