# Review of PRE-14.4 (Opus 5.5 at high effort, 2026-12-13): the reviewer's report, then what the session ran

By the harness: 101,902 tokens, 16 tool uses, 9.0 minutes. Brief: `../brief.md`.

**Findings: 0 critical, 0 high, 0 medium, 3 low. 2 test gaps, each shown by a mutant. The
step can stand as it is**: the basis postsolve does what the row says; no wrong answer,
status or count was found.

## Findings

1. **Low: `reduceBasis` does not undo `expandBasis` for one case**: a `.fixed` logical of
   a merged equation whose two ends came one from each row. Kept row `x + y ≤ 5`, removed
   row `2x + 2y ≥ 10`, x and y in [0, 10], merged row [5, 5]: with no duals or a dual of
   0 the expanded basis is (basic, atLower, atUpper, basic), which is right; reducing it
   gives back `.atUpper`, not `.fixed`. It is the "Known not to" case the step's own doc
   comment lists; `.atUpper` on an equation row names the same value. Test:
   `findings/PRE144FindingTests.swift`,
   `aFixedMergedEquationWithAnEndFromEachRowReducesBackFixed` (red, 2 issues).
2. **Low, wording:** the `reduceBasis` doc comment says the one basis of 600 that does
   not reduce back "was not looked into". It is exactly finding 1: P7 alone, seed 93, the
   basis of columns; kept row 4 is [−∞, 12.112151066052956], removed row 5 has
   λ = −0.8307675996334808 and supplied the lower end, so the merged row is an equation;
   the reduced `.fixed` becomes kept `.atUpper` with the removed row basic and comes back
   `.atUpper` (`mutants/run-probe.log`). The author's report repeats the claim.
3. **Low: the test's planted part is weaker than the row's "Done" clause** ("statuses
   consistent with the row activities on the 100 instances"): on the planted instances
   it checks the count of basic columns, that the basis factors when the reduced one
   does, and that a nonbasic removed logical names a finite bound (or an equation for
   `.fixed`); it computes no activity there (only on the 6 hand pairs), and the round
   trip through `reduceBasis` is printed, not asserted. No separate test: the two gaps
   below show what it lets through.

## Test gaps (the step's suite stays green under both mutants)

- **M1** (`mutants/M1-removed-equation-not-fixed.diff`): the removed row's logical is
  written at its side even when the original row is an equation, instead of `.fixed`.
- **M2** (`mutants/M2-reduce-fixed-dropped.diff`): in `reduceBasis`, a `.fixed` removed
  logical leaves the kept row basic instead of making it `.fixed`.
- They survive because no hand pair has a removed row that is an equation. Killing test:
  `mutants/PRE144GapTests.swift`, `aRemovedEquationThatSuppliesTheEndIsFixedAndReducesBack`
  (kept `x + y ≥ 1`, removed `2x + 2y = 6`, merged [3, 3], both ends from the removed
  row): clean 226 tests green; M1: only the gap test fails, 2 issues; M2: only the gap
  test fails, 1 issue.

## Confirmations

- Run: `duplicateRowsPostsolveTheBasis` green; it prints 9, 11 and 10 removed rows with a
  nonbasic logical and 199, 200 and 200 bases that reduce back, as the author reported.
- Read, not run: the bound side for λ > 0 and λ < 0; −0.0 and NaN fall into the "no dual"
  branch; the `.fixed` choice with a dual of 0 matches its comment; the dual transfer
  inside `expandedBasis` decides on the same number as `expandDual`; each case adds
  exactly one basic column; for an exact pair the determinant is ±λ times the reduced one
  in the exchanged case and the reduced one otherwise; `reduceBasis` walks forward and
  `expandBasis` in reverse, right also for two merges into one row; the new comments are
  true of the code.

## Not checked by the reviewer

`expandBasis(_:primal:)` and `expandBasis(_:duals:primal:)` with merges; an engine started
from an expanded basis; a row whose bounds an earlier slack-column step widened before
the merge (`.fixed` is decided from the original row's bounds); the crossing-ends case
with a basis; rounded or near pairs and the conditioning of the expanded basis; the Lean
file; the mutant that drops the dual transfer inside `expandedBasis`.
