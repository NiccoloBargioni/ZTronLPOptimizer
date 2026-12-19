# Review of PRE-14.5 (Opus 5.5 at high effort, 2026-12-13): the reviewer's report, then what the session ran

By the harness: 118,746 tokens, 23 tool uses, 9.2 minutes. Brief: `../brief.md`.

**Findings: 0 critical, 1 high, 0 medium, 0 low. The step cannot stand as it is**: its
test is sound and does what the row asks; the problem is in the code the step relies on.

## Finding 1 (high): a chain of merges declares a feasible problem infeasible

Where: `duplicateRows()`, "The verdict", in `PresolveRules+DuplicateRows.swift`.

When a kept row takes a second row, the verdict compares that row's end with the kept
row's ends as they are by then. Those ends can belong to the first removed row, which was
a near multiple with its own deviation E1. The verdict allows only for the second row's
deviation (`gap > tolerance + E2/|λ2|`) and leaves out E1/|λ1| for an end the first merge
supplied. A single pair has the guard; the chain gets past it.

Smallest example, measured: x in [−1, 1], y in [0, 1], feasibility tolerance 1e-7.

- row 0: `1e6x + 1e6y ∈ [−1, 1]`;
- row 1: `x + (1 − 5e-11)y ≤ 5e-7`: λ = 1e-6, E1 = 5.0e-11, within the removal tolerance:
  merged, and row 0 takes the upper end 0.5;
- row 2: `2e6x + 2e6y ≥ 1.000002`: λ = 2, exact, E2 = 0. Its lower end is 0.500001: a gap
  of 1.0e-6 against a tolerance of 1e-7. The run returns `.infeasible`.

Exact arithmetic over the stored doubles (`work/exact2.py`): the point y = 1,
x = 5.0003e-7 − 1 satisfies every row (row 1 by 2e-11, row 2 by 5.8e-5): row 1 allows
E1/|λ1| = 5e-5 more than the end 0.5 says. Rows 1 and 2 alone, without row 0, are left
alone, as the single-pair rule asks. The same hole by reading, not run: a first merge
that passed as a rounded multiple with a column without a bound (E1 = ∞) still gives a
verdict in a chain; a single pair never would.

Test: `findings/PRE145ChainVerdictFindingTests.swift`:
`aChainOfMergesIsNotInfeasibleWhereAPointSatisfiesEveryRow` (red);
`theSameRowsWithoutTheHubAreLeftAlone` (green, the single-pair behaviour).

The decision this needs, in the reviewer's words: the row and the comment say "against
the kept row's entries and the ends it has by then" and nothing about the verdict. Two
ways out: carry the deviation of each end the kept row took (E/|λ| of the row that
supplied it) into the verdict, with no verdict where it is infinite; or give no verdict
where the crossed end came from an earlier merge that was not exact.

## Gaps

None shown by a surviving mutant. One mutant aimed at the chain (the branch of
`expandBasis` that turns a `.fixed` kept logical into `.atLower`/`.atUpper` removed) is
caught by the reviewer's chain test and also by the existing
`duplicateRowsPostsolveTheBasis`: not a gap (`work/confirmations/`).

## Confirmations

- Run: `PresolveTests` green, 226 tests; `threeCopiesOfARowLeaveOne` prints 601 merges, 0
  kept rows taking more than one row, 15 planted duplicates plus 1 other row supplying an
  end.
- The merges and statistics (read, and run through the test): each merge is judged
  against the kept row's entries, the current ends and the detection's λ; one firing and
  one removed row per merge.
- The dual (read; both cases run through the test): the reverse walk is right for a
  chain, also where a later merge replaced an end an earlier one had supplied (the
  earlier flag is out of date and never read with a non-zero dual).
- The basis in a chain that makes a range row an equation (run,
  `work/confirmations/PRE145ChainFixedGapTests.swift`): rows `[0, 10]`,
  `2x + 2y ∈ [−20, 10]`, `3x + 3y ∈ [15, 30]` reduce to x + y = 5 with a `.fixed`
  logical; expanded without duals: row 0 basic, row 1 at upper, row 2 basic.
- The new comments are true of the code (read).

## Not checked by the reviewer

`reduceBasis` on bases that did not come from `expandBasis`, in a chain where a later
merge replaced an end (by reading the kept row gets the earlier row's side: a valid side,
a different value); chains of three or more; a moved end and the rounding records within
a chain; chains under the v0.1 rules with P7; the Lean statement 2 for three rows.
