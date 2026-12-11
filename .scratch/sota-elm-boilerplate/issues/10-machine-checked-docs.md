# 10 — Docs become machine-checked, or they are labelled Box 1

Type: task
Status: resolved
Blocked by: 03

## Question

`CONVENTIONS.md`, `GUARANTEES.md`, `AGENTS.md`, and `README.md` all make claims
about the code. Some are verified; some are stale. Verified today:

- `CONVENTIONS.md` C1 claims "no `Effect` monad" while `app/Effect.elm` is live.
- `rendered-types.json` names elm-ui and `Element`, which are not installed.
- `GUARANTEES.md` Box 3 row "Money is exact, and `Email` is verified" is Box 3
  *only because* the constructor is unexposed — which the file does say, but the
  table header still reads as unconditional.

The synthesis' point is that **a docs claim not tied to a check is Box 1**. That
is fine — but it must be *labelled* Box 1, and the ones that can be checked
should be.

**Resolve:**
1. After tickets 01–07 land, reconcile all four docs with the code. Every
   guarantee row in `GUARANTEES.md` names a canary file or a check number, so a
   reader can go look.
2. Add a check that **at least one doc claim is machine-linked**: e.g.
   `GUARANTEES.md` rows of the form `| claim | tested by <canary path> |` are
   parsed, and verify.sh fails if a named canary does not exist. (Not full prose
   checking — just "the evidence you cite exists".)
3. Explicitly list the Box 1 residue in one section so an agent knows what is
   *not* enforced.

Deliverable: docs reconciled + a `tested by` link check in `verify.sh`.

## Answer

**All four docs reconciled, and every cited evidence path is now checked.**

### 1. `GUARANTEES.md` rewritten around boxes, not tables

The old file had a Box 3 row "Money is exact, and `Email` is verified" with a
footer caveat, and a Box 2 table whose rows cited canaries in prose. It now has:

- one Box 3 table (nothing to check — the compiler enforces it),
- one Box 2 table where **every row's last column is a canary path**, and the
  "why not Box 3" column states the mechanism that makes a check necessary,
- one Box 1 section listing the residue explicitly, so an agent knows what it
  cannot rely on,
- a "where the gate is weakest" section naming four real limits rather than
  burying them.

The `Email`/`Money` row now carries its condition inline: it is Box 3 *only
because* the constructor is unexposed, and `Factory.OpaqueDomain` is the Box 2
backstop that keeps it true.

### 2. Machine-linked evidence: gate check 9

`scripts/verify.sh` check 9 parses every `canary/…` and `tests/…` path out of
`GUARANTEES.md`, resolves it against `canary/`, `canary/src/`, or the repo root,
and fails if it does not exist. The doc also fails if it cites **nothing**, so it
cannot pass by claiming nothing testable.

Proven to fail: appending a row citing `Violations/Ghost.elm` produces

    FAIL GUARANTEES.md cites `canary/Violations/Ghost.elm`, which exists at none of [...]

This is deliberately narrow. It cannot check that a sentence is still *true* —
only that the evidence it points at exists. That limitation is stated in the doc.

### 3. Stale claims fixed

- `CONVENTIONS.md` C1 said "there is no `Effect` monad in `src/`" — true — but
  described `Effect` in a way that matched the old starter. It now describes the
  actual five-function adapter and why domain constructors were removed.
- `README.md` said "seven checks" and listed layout without the third page.
  Updated to ten checks, three pages, and the real `Api.elm`.
- `AGENTS.md` said `npm run build` "is NOT a gate". It still is not — but check 7
  **does** run `elm-pages build`, and the difference is now explained: build
  catches type errors, `verify` is the full gate.
- `rendered-types.json` listed `mdgriffith/elm-ui` as **both** a renderer and in
  `nonRendering`. Check 5 now refuses any package in both sets; that
  contradiction was live and uncaught.

### 4. Box 1 residue listed

`docs/GUARANTEES.md` § "Box 1: prose only" now names six items, including two
this ticket surfaced: state does not survive navigation (a property of the shape,
not a check), and a non-`Domain.` module can still expose a constructor.
