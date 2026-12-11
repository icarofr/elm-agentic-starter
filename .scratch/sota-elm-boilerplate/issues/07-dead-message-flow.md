# 07 — Give `NoDeadMessage` flow sensitivity (or state the limit as final)

Type: task
Status: resolved
Blocked by: —

## Question

`NoDeadMessage` (E6) counts a constructor as produced when it is an **argument**
of an expression, and refuses to count one inside a `List Msg` literal. That
closed the `ghostList` bypass. It still cannot see:

- `ignore ClickedGhost` — produced, then discarded.
- `let _ = ClickedGhost in ...`
- a constructor returned from a helper nobody calls.

The notes repo (`docs/07-synthesis.md` §7, `GUARANTEES.md` weakness 2) says this
needs bounded taint/flow analysis and recommends accepting the gap.

**Resolve one of:**
- **(a)** Extend the rule to reject a constructor in *non-tail, unused* position
  (a `let` binding never referenced, a `_ ->` body, an argument to a known-
  discarding combinator). Partial but strict.
- **(b)** Accept the limit, and make `GUARANTEES.md` + the rule's docstring say so
  in one sentence **and add a canary that demonstrates the accepted-unsound case**
  (`canary/src/Violations/DeadButSent.elm`), so the limit is a tested fact, not
  prose.

Recommendation: **(b) + a small (a)** — the canary proves we know, and catching
`let _ = Ctor in` is cheap and high-signal.

## Answer

**Option (b) plus the smallest useful slice of (a): the limit is now a tested
fact, and the gate defends it in both directions.**

`canary/src/Violations/DeadButSent.elm` contains a `Msg` whose only constructor
is passed to `discard : a -> Maybe a`, which drops it. That is the accepted-
unsound case: produced as an argument, then thrown away, invisible to a
positional rule.

It is registered as a **`knownLimit`** rather than a canary, and `verify.sh`
asserts `Factory.NoDeadMessage` reports **zero** findings there:

```
PASS Factory.NoDeadMessage does not fire on src/Violations/DeadButSent.elm (recorded limit)
```

The assertion is deliberately bidirectional. If a future, stronger rule starts
catching the file, the gate fails and says so — "either the rule got stronger
(move the case to canaries) or this registry is stale". A documented limitation
that nothing checks is just prose; this one is a test.

What was **not** done, and why: real flow analysis (`ignore ClickedGhost`,
`let _ = Ctor in …`). That needs cross-call data-flow, and a syntax-tree
approximation would false-positive on real code — `identity Clicked` plumbing is
legitimate and indistinguishable from discarding without following the callee.
The honest trade is the recorded limit, not a rule that is wrong ten percent of
the time and gets suppressed.

`GUARANTEES.md` still carries the prose version; ticket 10 makes it cite this
canary instead.
