# Closing review of group PRE-15 (rule P8, duplicate columns: detection and domination)

Reviewer: Opus 5.5 at high effort, 2026-12-14, the agent row PRE-15.6 names. Saved by the
session from the agent's final message (a sub-agent cannot write a report file). Cost by
the harness: 149,288 tokens, 43 tool calls, 10.7 minutes. Brief: `brief.md`; the
specification as the reviewer had it: `spec-extract.md`. The reviewer's files as it left
them: `reviewer/` (`findings/`, `gaps/`, `mutants/`, `confirmations/`, `logs/`).

## What the session checked afterwards, and what it corrected

- **The reviewer's numbers for finding A were wrong, the finding is right.** The reviewer
  took the removal tolerance of a row for 1e-9. It is the feasibility tolerance, 1e-7,
  times `min(1, max|a|)` (`removalTolerance(row:)`), 1e-7 for every row of its examples.
  Its example (ranges of 11, three fixings, row 1 moved by 2.97e-9) therefore stays 34
  times inside the tolerance, and its test failed only against a threshold of its own.
  The session scaled the ranges to 1100: each fixing passes the range test alone
  (9e-11·1100 = 9.9e-8 ≤ 1e-7), the three together move row 1 by **2.97e-7 against 1e-7**
  (measured in the checkout). With v0.1 and P8 the presolve answers "solved" with that
  point. The test in the repository is the session's version.
- **Finding B stands against the right tolerance**: the reduced cost of the fixed column
  is −8.99e-7 for c_m = −1e4 (measured, as the reviewer's), 9 times the dual feasibility
  tolerance of 1e-7, and **−9.0e-3 for c_m = −1e8** (the reviewer's estimate, now run).
  The test's threshold is the dual feasibility tolerance instead of 1e-9.
- The gap tests pass in the checkout; a comment that said "≤ 1e-9" now says 1e-7. Mutant
  01 in a scratch copy: the group's 239 tests pass and only the gap test fails. Mutant
  02: the run stops on the precondition of `deactivate` (`session-mutants.tsv`,
  `session-mutant-*.log`).
- The two confirmation runs are in the repository as green tests
  (`Tests/ZTronLPSimplexTests/ReviewPRE15GroupSimplexConfirmationTests.swift`): 201
  firings on 30 planted instances, worst relative objective gap 3.1e-15; 325 firings and
  556 optimal comparisons on 400 random problems. Run in the checkout:
  `session-run-1.log`.
- Tests in the repository: `Tests/ZTronLPCoreTests/ReviewPRE15GroupFindingTests.swift`
  (red on purpose: 2 tests, 3 issues), `ReviewPRE15GroupGapTests.swift` (green, 2 tests).
- Nothing was repaired.

## The reviewer's report, as handed back

**Findings: 0 critical, 2 high, 0 medium, 0 low.** The group can stand as an opt-in rule.
Both findings are in the near-multiple branch of the residual test. They need constructed
data at the edge of the tolerances, and neither can reach a caller who did not name
`.duplicateColumns`.

All paths below are relative to the review folder of the scratchpad. I spent about 15
minutes.

### Finding A (high): several near multiples fixed into one staying column add up past the row's tolerance

- **Where:** `Sources/ZTronLPCore/Model/PresolveRules+DuplicateColumns.swift`,
  `duplicateColumns()`, step 4 (the range test).
- **What is wrong:** each pair is checked against `removalTolerance(row:)` on its own.
  Nothing keeps count of what earlier fixings in the same call already took from that
  row. This is the column version of the row merge's chain defect (open question 34).
  Item 35's list of "what (b) leaves open" does not mention it.
- **Example:** columns j = (1, 1, 0) on [0, ∞); k1, k2, k3 = (1, 1 + 9e-11, 0) on [0, 11];
  m = (−1, −1, 1) free. Rows (all equations): row 0 = 0, row 1 = 33·9e-11, row 2 is
  x_m = 33. Costs (0, 1, 1, 1, 0), P8 alone. The problem's only point is x_j = 0, x_k = 11
  each, x_m = 33. Each pair passes the range test: 9e-11·11 = 9.9e-10 ≤ 1e-9. *(The
  session: the tolerance is 1e-7, see above.)*
- **Measured:** 3 fixings (columns 1, 2, 3 at 0). The reduced columns are [0, 4], and the
  reduced problem's only point, expanded to [33, 0, 0, 0, 33], misses row 1 by 2.97e-9.
  That is three times the row's tolerance *(the session: 0.03 of it; with ranges of 1100
  it is 2.97 times)*, so a feasible problem is lost. The presolve itself does not say
  "infeasible". Two such fixings already miss by 1.98e-9.
- **Test:** `findings/ReviewPRE15GroupFindingTests.swift`,
  `severalNearMultiplesIntoOneColumnStayInsideTheRowTolerance`.
- **Reach:** only with `.duplicateColumns` named.

### Finding B (high): a near multiple fixed through the range test comes back with a reduced cost of the wrong sign

- **Where:** `duplicateColumns()`, step 4. The postsolve is P4's and adds nothing to the
  duals. Lean statement 6's shift Σ y_i·r_i is not bounded by anything in the test:
  |r|·w is bounded, |y| is not, and the cost gap may be as small as the 1e-10 band.
- **Example:** columns j = (1, 1) on [0, ∞), k = (1, 1 + 9e-11) on [0, 10], m = (1, 0) on
  [0, ∞). Rows: x_j + x_k + x_m = 2 and x_j + (1 + 9e-11)·x_k = 1. Costs
  (1, 1 + 1e-9, −1e4), P8 alone. j is cheaper (the gap of 1e-9 is outside the 1e-10
  band), λ = 1, and 9e-11·10 = 9e-10 is inside the tolerance, so k is fixed at 0.
- **Measured:** the reduced problem's optimal duals (basis {j, m}) are y = (−10000, 10001),
  and they pass through `expandDual` unchanged. The reduced cost of k at its lower bound
  is −8.99e-7. The returned point is therefore not optimal in the original: moving x_k to
  about 1 lowers the objective by about 9.0e-7 from −9999, about 9e-11 relative. The size
  of the error grows with |y|. With c_m = −1e8 it would be about 9e-3; that figure is
  estimated, not run *(the session ran it: −9.0e-3)*.
- **Test:** same file, `aNearMultipleFixedThroughTheRangeKeepsTheSignOfItsReducedCost`.
- **Reach:** only with the rule named.
- **For rounded multiples:** the same mechanism applies, with r of 4 rounding units. It
  needs |y| around 1e7 to show, and I did not build it.

### Gaps in the tests

1. **`/|λ|` in the range test when the fixed column is j.** A real gap. Mutant
   `mutants/01-no-division-by-ratio.diff`; gap test
   `aNearMultipleWithAFixedKeptColumnIsJudgedPerUnitOfZ`: j = (1, 1) on [1, 11],
   k = 1000·(1, 1 + 9e-11) on [0, ∞), costs (1, 999). With the division the test reads
   9e-10 and fixes j; without it, 9e-7, and the pair is left. On the mutant the group's
   239 tests all pass and only the gap test fails.
2. **Skip of a pair whose kept column an earlier pair fixed.** Not a gap: on mutant
   `mutants/02-no-skip-of-a-fixed-kept-column.diff` the existing group tests already stop
   on `deactivate`'s precondition ("the column was removed before"); the catch is a
   crash, not an assertion. Gap test `aKeptColumnFixedByAnEarlierPairIsNotFixedAgain`
   (j = (1, 3) on [1, 10], k1 = 2j, k2 = 3j, costs (3, 5, 8)): passes on the code, stops on
   the mutant. Sharper, but not needed.

### Confirmations

- **Gating (read, not run):** `duplicateColumns()` is called only from `runPasses()`
  behind `rules.contains(.duplicateColumns)`, and it guards the same condition itself;
  `.all` does not hold `.duplicateColumns`; `Simplex` and `InteriorPoint` call
  `Presolve.run` without options, so no engine caller can reach P8; `group.diff` changes
  exactly three files under Sources plus three test files.
- **The four cases and their signs (read and checked by hand):** the table,
  `removedIsCheaper`, `value` and `atUpper` match the exchange argument for both signs
  of λ.
- **Engines through the rule (run):** the reduced problem of `.all ∪ P8` and of P8 alone,
  solved with `Simplex(.dual, presolve: false)`, against Simplex on the original problem:
  30 planted instances, 201 P8 firings, worst relative objective gap 3.1e-15 for both the
  engine's objective and the expanded primal.
- **λ < 0, three multiples, every cost order (run):** 400 random small problems, each with
  three exact multiples of one column, ratios from {−3, −2, −1.5, −1, −0.5, 0.25, 1.5, 2,
  3, 4}, bounds finite or infinite, integer costs; P8 alone and `.all ∪ P8`. 325 P8
  firings and 556 optimal comparisons, all within 1e-7. P8 never called a problem
  infeasible that the engine found optimal, and never turned an unbounded problem
  optimal. Three early mismatches came from the harness, not from P8 (an empty column
  with an unbounded improving cost recorded as `pre.unboundedColumn`). No wrong fixing
  was found on exact multiples.
- **Healthy pairs refused (run):** exact rationals: decimal entries (tenths and
  hundredths) times ratios {3, 7, 1/3, 1.1, −3, 1.3, 9}: the worst fused residual is 3.30
  rounding units against the allowed 4, so none is refused.

### What the reviewer did not check

- Row-by-row conformance beyond reading rows PRE-15.1 to PRE-15.6 and open questions 34
  and 35.
- The detection's details: stored zeros, two entries of one row in a column, singleton
  or slack columns and their order against P5.
- `changed` and termination after `normalizeBounds`, statistics and
  `usedRulesBeyondV01`, `expandBasis` and `reduceBasis`, InteriorPoint.
- The other mutants: the signs, the band and its `max`, `atUpper`, the finite-bound
  guard, the `rounded` constant, `!isInteger`; and three of the five branches the author
  named: a non-zero fixing over an infinite range, the reason path of `normalizeBounds`,
  the 2⁻⁹⁶⁹ guard.
- The Lean file was not read.

### State left behind

`pkg/Sources` restored (each mutant applied with `patch` and undone with `patch -R`,
then `cmp` against a saved copy and `diff -q` against `after/`); the test files copied
into `pkg/Tests` removed.
