# Fix cycle 2 of the free columns (Opus 5.5, max effort): the agent's report, and what the session measured

Recovered from the agent's hand-back, 2026-12-12 (523,394 tokens, 26 tool calls, 17.6 minutes as the task reports them).
The brief is `free-column-fix2-brief.md` beside this file. **Cycle 2 is not in the checkout**: its code and tests are kept in
`free-columns-fix2/` (`GomoryCuts.swift.txt`, `CutTests+FreeColumns.swift.txt`, the two diffs against cycle 1, its logs).

## What the session measured (cycle 2 against cycle 1, the 3,000 generated problems, all bases)

- Exact check of cycle 2's finished cuts: 22,243 cuts, 675,852 evaluations at feasible integer points, 0 violations
  (`free-columns-fix2/exact-check-generated-problems.txt`).
- At the product's own optimum: of the 7 rows cycle 1 leaves `.unbounded`, 6 have a cut and 1 is `.cleaned` (problem 1295);
  no cut is lost; 1 cut has other numbers.
- At the other bases: 46 rows win a cut, 1 goes from `.unbounded` to `.cleaned`, **9 rows that have a cut with cycle 1 are
  `.cleaned`** (3 of them were violated by more than 0.5); 18 cuts have other numbers.
- The three "two free columns" models of cycle 1's family test lose their cut (the agent's finding 1).
- So: 52 cuts won, 9 lost, and the red test of the brief not turned green. The brief's claim that problem 1295 has its cut in
  another order was the session's and is wrong (the agent's finding 2). Kept at cycle 1; the choice between the two orders,
  or both tried in turn, is the owner's.

## The agent's report

The ranking you decided for cycle 2 does not make the red test pass, and it loses cuts that cycle 1 gives. Under the standing rule (stop and report if the repair refuses a row that has its cut today) I built it exactly as decided, put the failures in named tests, and did not design anything else. Nothing committed, nothing downloaded, no agents. About 18 minutes (11:23 to 11:41).

**Finding 1: rows that have their cut with cycle 1 lose it.**
- All three "two free columns" models of my cycle-1 family test now come back `.cleaned`.
- In each, x₁ cancels to rounding noise, so it needs two rows to reach 0: its own row, which raises it, and the shared first row, which lowers it.
- Cycle 1 paid x₁ first and used both. The ranks give x₁ rank 0, so it is paid last and may only use its own row. The noise is paid upward and kept below the floor, and `Cut.clean` refuses the cut.
- Test: `findingTheRanksLoseTheCutsOfTheTwoFreeColumnModels`, under "MARK: findings", marked `withKnownIssue` (3 known issues).

**Finding 2: the red test is not repaired.**
- `twoFreeColumnsThatShareTheirRowsArePaidInTheOrderThatWorks` now fails with `.cleaned` instead of `.unbounded(column: 3)`.
- Problem 1295 before the step: x₂ is noise of known sign (ĉ = 4.4e-16, E = 1.1e-16). To reach 0 it needs a side that lowers it, and only rows 1 and 2 offer one; both hold x₃. x₃'s only rows are also 1 and 2.
- With the ranks, x₂ is rank 0 and x₃ rank 1. x₃ is paid by a shared row, then x₂ by row 0, which can only raise it. x₂ ends at 8.9e-16 against a floor of 2.3e-5, and `clean` refuses the cut.
- Both columns do end exact, as the brief says, but an exact tiny coefficient on a free column is still refused by `clean`.
- Under cycle 1's pay rules no order gives this row its cut: x₂ first leaves x₃ without a row; x₃ first leaves x₂ without a row that lowers it. That contradicts the brief's statement that the cut exists in another order.
- Test: `findingTheRowOf1295IsCleanedAfterTheRanks` (`withKnownIssue`, 1 known issue).

**What the ranking does fix:** problems 788 and 860. Both reproduce their cycle-1 refusals (`.unbounded` on x₄ and x₁) and now get cuts.

**Done list status:**
- Strict build: clean.
- CutTests: 184 tests (175 + 9) pass, with 4 known issues, all in the two findings tests. `theCutsOfTheNetlibProblemsEndToEnd` passes with its counts unchanged.
- CutReviewFindingTests (`--no-parallel`): 53 tests, 78 issues, identical issue by issue to a cycle-1 run of the same files. Only the red test's message changes. The target of 52 failing / 77 issues is not met.
- Lint: only the two known UnscaledResolveTests items.

**Changes per file** (diffs are against the checkout, which still equals cycle 1):
- GomoryCuts.swift: 1880 → 1953 lines (+123 −50).
  - `payFreeColumns` (signature unchanged) now runs the decided steps: `.notFinite` first; then build T and the ranks; `.unbounded` on the lowest unranked column with an error, with nothing changed; then pay in descending rank, using allowed rows only.
  - The free columns with an error are collected once. The old filter is kept: a row that holds a column that has already had its turn is never used, so validity does not rest on the ranking.
  - `pay(column:by:to:lp:)`, the targets, the two pays to 0 and the rounding are untouched.
  - Docs:
    - The step's doc now covers the order, the allowed rows, the refusals and a Cost line (O(|T|·W) for the ranking). It says the ranking is not shown to find an order wherever one exists, and states the limitation behind both findings.
    - Per your correction, pays are described as R10 (with R11/R12 for pays to 0) applied one after another, each result the premise of the next. R9 is cited only as one pay over a list of columns.
    - The gomoryCut free-column paragraph and `Refusal.unbounded` ("no rank") are updated.
- CutTests+FreeColumns.swift: 641 → 951 lines (+306 −12).

**New tests.** All step tests are red on cycle 1 and green now. Δ = 2E/|a|; every side used is an upper side.
1. `aHigherColumnWhoseRowsAllHoldALowerOneIsPaidFirst`
   - Rows: x₀ + 2x₁ ≤ 8 and 4x₁ + 2x₂ ≤ 4. x₁ = 0.5 and x₂ = 0.75, each with E = 2⁻²⁰.
   - x₂ is paid first: Δ = 2⁻²⁰, x₁'s error becomes 5·2⁻²⁰.
   - Then x₁ by row 0: Δ = 5·2⁻²⁰, x₀ gets 5·2⁻²⁰, constant error 11·2⁻¹⁸.
2. `aColumnWithARowOfItsOwnLeavesTheOtherColumnAlone`
   - Covers both reasons x₁ prefers the shared row: the larger entry, or the cut's side.
   - x₂ (no error) is skipped. x₁ is paid by its own row: c′ = 0.75 − 2⁻²⁰, x₀ gets 2⁻²⁰, constant 2⁻¹⁷. x₂ keeps error 0.
3. `aChainOfThreeIsPaidFromTheTop`
   - Paid in the order x₃, x₂, x₁, with Δ = 2⁻²¹, then 3·2⁻²¹, then 7·2⁻²⁰.
   - Final coefficients: 0.5 − 7·2⁻²⁰, 0.75 − 3·2⁻²⁰, 0.625 − 2⁻²⁰. x₀ error 7·2⁻²⁰, constant error 2⁻¹⁴.
4. `aColumnPulledInByARowIsPaidAfterTheColumnThatUsedItOrTheRowIsNotAllowed`
   - Pulled in and ranked: paid after the column that used its row (9·2⁻¹⁸).
   - Pulled in but unrankable (stored twice in the row): that row is not allowed, and the own row pays (x₀ 2⁻²⁰, constant 2⁻¹⁷).
   - No other row: `.unbounded(column: 1)`, unchanged bit for bit.
5. `twoFreeColumnsHeldTogetherByTheirRowsAreRefusedUnchanged`: `.unbounded` on column 2, or on column 1 when both have errors; the substitution bit for bit as before.
6. `notFiniteComesBeforeUnboundedWhicheverColumnComesFirst`: four cases (NaN error, ∞ coefficient, NaN on the lower column, a negative error).
7. `theRowsRefusedForTheOrderOfThePaysHaveTheirCuts`, the cut-level test, with feasible points built from the rows:
   - 788: violated by 0.99991777; 516 points, 20 far out (x₃ = 1e6, x₄ ≈ −2.9e6); least spare 7.7.
   - 860: violated by 0.9999999755; 87 points, 6 far out (x₃ = −1e6); least spare 2.5e-8.
   - 1295 is in finding 2.
8. The two findings tests above.

**Cycle-1 expectations that changed:**
- `aSecondFreeColumnIsPaidByARowWithoutTheFirst`, its last case: `.unbounded(column: 2)` became `.unbounded(column: 1)`, with the substitution now unchanged. The one row holds both columns, so neither is ranked and the lowest column with an error is named before any pay. Its first comment now describes the ranks; its numbers are unchanged.
- The family test: the three two-free-column models moved into finding 1 (family 23 → 20). The check that "the outside row is needed" went with them.

**Not done:** the red test, and so the 52 / 77 target. Whether to apply this, or what repair to try instead, is your call. There is no red-stub.diff: the new tests were shown red against cycle 1's code itself.

Files are in /private/tmp/claude-501/s/496794050816/scratchpad/kits/CUT-06-free-fix2/:
- files/Sources/ZTronLPBranchAndBound/Cuts/GomoryCuts.swift
- files/Tests/ZTronLPBranchAndBoundTests/CutTests+FreeColumns.swift
- GomoryCuts.swift.diff
- CutTests+FreeColumns.swift.diff
- red-finding.log
- red-new-tests.log
- green.log
- findings.log
- findings-cycle1.log (the baseline used for the comparison)
- build.log
- lint.log
