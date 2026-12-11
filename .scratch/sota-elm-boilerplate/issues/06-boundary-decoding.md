# 06 — Boundary decoding: prove the edge is parsed, not validated

Type: task
Status: resolved
Blocked by: —

## Question

D1 makes `Email`/`Money` unforgeable. `Requests.elm` decodes them correctly
(`Email.fromString` via `Decode.andThen`, `Money.fromCents`). But nothing
**checks** that every external boundary goes through a decoder rather than
building a domain value from raw fields.

Zen-of-James' "parse, don't validate" is satisfied by the *design* (`fromString`
returns `Result`), not by the *gate*. An agent can add
`Domain.Email.Email rawString` in a module outside `Domain.Email` — wait, it
cannot: the constructor is unexposed. Good. But it *can* add a decoder that does
`Email.fromString >> Result.withDefault (Email.unsafe "x")` if such a helper
exists, or add a new domain type with an exposed constructor.

**Resolve:**
1. Confirm no `unsafe*` / `withDefault`-style escape hatch exists in `src/Domain/`.
2. Add a rule: **a module outside `Domain.<Name>` may not define a function that
   constructs a `Domain.*` value except through the module's own parser** — or,
   more tractably, **every `type` in `src/Domain/` with a single `String`/`Int`
   argument must not be pattern-matched outside its own module** (which catches
   the "expose the constructor and forge it" regression).
3. State plainly in `GUARANTEES.md` what remains Box 1 (an agent adding a *new*
   domain type with an exposed constructor).

Deliverable: rule + canary + doc correction.

## Answer

**No escape hatch existed; the real gap was the unenforced encapsulation, and that
is now Box 2.**

Steps 1 and 2 of the ticket:

1. **Confirmed no `unsafe*` / `withDefault` / `Debug.todo` escape hatch** exists
   in `src/Domain/`. `Email` and `Money` both store an unexposed constructor and
   expose only `fromString` / `fromCents`.
2. **The tractable rule, implemented:** `Factory.OpaqueDomain` rejects a
   `Domain.*` module that exposes a custom type's constructors
   (`exposing (Email(..))` or `Email(Email)`). It reads
   `Exposing.TypeExpose { name, open }` — `open = Just _` is precisely the
   `Type(..)` spelling.

Verified against the **real code**, not just a canary:

```
sed -i '' 's/exposing (Email, toString, fromString)/exposing (Email(..), .../'
→ FAIL Factory.OpaqueDomain reports 1 finding(s) in src/ or app/
```

That is the two-character diff this whole substrate is built to survive. Before
this rule it compiled, formatted, and passed `verify` with exit 0 — the Box 3
claim silently became Box 1.

Canaries: `canary/src/Domain/Forgeable.elm` fires it;
`canary/src/Domain/Sealed.elm` (`exposing (Sealed, fromRaw, toRaw)`, the correct
shape) must stay clean, and does. Removal silences it.

3. **What remains Box 1, stated:** an agent can still *write a new* domain module
   with an exposed constructor under a name that does not start with `Domain.`
   (`src/Foo.elm` with `type Bar = Bar String`). The rule keys on the `Domain.`
   prefix because that is the declared home for the pattern; a repo-wide
   "every single-argument custom type is opaque" rule would false-positive on
   unions and state machines. `GUARANTEES.md` gets this sentence in ticket 10.

Also worth stating: `type alias` is rejected by construction, not by this rule —
an alias of `String` cannot be opaque, so it is the wrong tool, and D1 already
says so.
