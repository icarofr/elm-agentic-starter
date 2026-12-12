# ADR index

One file per decision. Read the file when you are about to change the thing it
governs, or when you are writing a rule that enforces it.

The numbering is stable and referenced from rules and docs. Do not renumber.
Numbering is also **checked**: gate check 17 fails on a duplicate or a skip, so
two branches cannot both claim `0016`.

**An ADR is append-only.** Editing a past ADR's body rewrites a record of what was
decided at a point in time, and a reader six months later cannot tell it was ever
different. To change a decision: write a new ADR, then append a dated line to the
old one: a line beginning `Superseded in part on YYYY-MM-DD by ADR NNNN`, naming
the new ADR. Check 17 fails a modification that removes or changes an existing
line, and passes one that only adds.

| ADR | Decision | Read it when |
| --- | --- | --- |
| [0001](0001-one-flat-model.md) | One flat model and one flat message | adding state or a message |
| [0002](0002-routes-alias-the-app.md) | Routes alias the app's model and message | adding a route |
| [0003](0003-one-effect-representation.md) | `Cmd` in the app, `Effect` only at the boundary | returning an effect |
| [0004](0004-remote-data.md) | Four-state remote data | modelling a request |
| [0005](0005-opaque-domain-types.md) | Opaque domain types | validating a scalar |
| [0006](0006-typed-styling.md) | Typed styling, no raw CSS | styling anything |
| [0007](0007-rendered-types-are-declared.md) | Rendered types are a declared list | adding a UI package |
| [0008](0008-gate-reviews-the-application.md) | The gate reviews the app, not only canaries | touching the gate |
| [0009](0009-silencing-is-confined.md) | Silencing is confined to generated output | editing the review config |
| [0010](0010-three-boxes.md) | Three boxes; no guarantee without a box | claiming a guarantee |
| [0011](0011-stateless-shell.md) | The shell is stateless and message-free | touching `app/Shared.elm` |
| [0012](0012-demo-has-a-backend.md) | The demo ships a real backend | replacing the fixture |
| [0013](0013-resolve-dont-match-text.md) | Rules resolve names, never match text | writing a rule |
| [0014](0014-comments-are-adrs.md) | Comments record nothing; decisions go to ADRs | you want to write a comment |
| [0015](0015-zero-findings-over-a-ratchet.md) | Elm keeps zero findings; the ratchet exists for rule *adoption* only | you are tempted to baseline a violation |
| [0016](0016-change-scoped-check.md) | The fast check runs what the change reaches | touching the check |
| [0017](0017-budgets-are-defects.md) | A slow stage is a defect, never a failure | a check feels slow |
| [0018](0018-commits-are-guarded.md) | The commit hook runs the fast check; nothing lands unguarded | editing hooks or CI |
| [0019](0019-compiler-proven-guarantees.md) | A compiler guarantee is pinned by a definition that stops building | claiming something cannot happen |
| [0020](0020-labels-are-claims.md) | A control's label is a claim a test must hold | adding or renaming a button |
| [0021](0021-sequences-are-a-test-shape.md) | A sequence is a test shape; one step cannot see history | a test passes but the flow is wrong |
| [0022](0022-a-row-must-name-its-mutant.md) | A row must name the test that catches its mutant | the harness says CAUGHT but the reason is wrong |
| [0023](0023-name-what-you-trust.md) | The report must name what it trusts | asking what a Box 3 row actually guarantees |
