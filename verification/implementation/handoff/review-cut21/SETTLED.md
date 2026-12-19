# The closing review of group CUT-21: what became of each finding

Report: `report.md` (Fable 5.2 · xhigh, 2026-12-18; 295,124 tokens, 31 tool uses, 13.2 minutes;
read-only, no build; its brief `BRIEF.md`, the diff it read `group.diff`, its own port of
`partner` and `aggregate` to Python and its runs under `scratch/`). It read the checkout after
the settlement of the five step reviews. Verdict: no critical or high finding; no exact point
of the problem removed by a returned cut, no trap, no hang (87,546 aggregations in chains of up
to four, in exact fractions, over five ranges of magnitude: none not implied). 11 findings: 2
medium, both of failing tests of the settlement; 9 low.

Settled by the session (Fable 5.2 · xhigh) the same day, **with no line of code changed**:
eight passages of documentation corrected (`MIRCuts.swift` 5, `Constants.swift` 1,
`MIRCutTests.swift` 2; the script that made the change checks that the lines which are not
comments are the same before and after), three failing tests stated anew and one comment
corrected in `MIRCutReviewFindingTests.swift`, 7 tests more in `MIRCutTests+ReviewGaps.swift`
and 2 more failing ones (the sections "Closing review of CUT-21"; the fragments are
`handoff/redgreen-cut21/kit/group-gaps.swift` and `group-findings.swift`, the script
`kit/settle_group.py`), 11 mutants in the scratch copy
(`handoff/redgreen-cut21/cut21-group-mutants.tsv`, made by `cut21-group-mutants.py`: 10 killed
by their new test, each passing every test there was before; 1 cannot be told from the code).
The reviewer's cases were first run on the code by two throwaway probes (`kit/probe1.log`,
`kit/probe2.log`), which is where the numbers in the tests' comments were checked.
`MIRCutTests`: 158 of 158 (`cut21-settled-group.log`, `cut21-settled-group-release.log`).

10 settled, 1 open.

| # | Grade | The finding | What became of it |
|---|---|---|---|
| 1 | medium, a test | `aRoundingResidueIsNotTheNextColumnToCancel` (item 51 (g)) asks that the residue stay in the aggregate, and for one multiplier: it fails under the repair its own comment names (the coefficient dropped, as HiGHS does). | **Settled.** The test asks for the outcome alone: the next column to cancel is w. It fails today on that one expectation (column 2 is named) and passes whether the residue is dropped for its price, passed over by `columnToCancel`, or never left. |
| 2 | medium, tests | `aColumnTheSearchBranchesOnIsFractional` (51 (b)) contradicts the green `fractionalIsMoreThanTheIntegralityTolerance` on the same call; `aColumnOnItsVariableBoundIsNotTheOneToCancel` (51 (c)) can pass only if `columnToCancel` finds the variable bounds itself. | **Settled.** Each states what should hold given the tolerance, or the bounds, as an argument: a local function takes it and hands on what the code takes today, with the repair's place marked. The green test stays as it is for the default tolerance. Both fail today on their one expectation. |
| 3 | low, a test gap | `aResidueOfUnknownSignNeedsBothBounds` accepts any side up to 16 units; with the smaller of the two bounds the side is 4 units, below the 8 owed. | **Settled.** `aResidueOfUnknownSignIsPaidAtTheLargerBound`: 10 units with c in [−2, 8] and in [−8, 2] (measured on the code, as the reviewer's port has it). Three mutants killed (the smaller bound; the upper alone; the lower alone). A fourth, the upper end of the range alone, **cannot be told from the code**: the sign is unknown only where the residue is held as 0 give or take the smallest double, and the two ends are then equal; the attempt is in the test (residues of exactly ±2⁻¹⁰⁷⁴ have a known sign and take the other branches). |
| 4 | low, a test gap | The near end of the residue's range for the far one passes every test: every residue of the tests is exact. | **Settled.** `aResidueThatIsNoDoubleIsPaidAtItsFarEnd`: δ = ±(1 − 2⁻⁶⁰), which is no double; the side must be 2 and 8, and the mutants store 2 − 2⁻⁵² and 8 − 2⁻⁵⁰, below what is owed. Two mutants killed. The reviewer placed the gap below 2⁻⁹⁶⁸; it is wider: any multiplier that is not `partner`'s can leave a residue that is no double (with `partner`'s it is the remainder of a division, and a double). |
| 5 | low, a test gap | No test hands `integer:` to `aggregatedMIRCuts`. | **Settled.** `theFlagsHandedInAreTheOnesRead`, on two models: three mutants killed (the argument ignored; the problem's flags handed to `mirCut`; to `columnToCancel`). The first version of the test left the second mutant alive (with no integer column `columnToCancel` named z first on the chain); the second model has c₁ farther from its bounds than z. |
| 6 | low, test gaps | Two mutants of `partner`: every stored entry of a row counted; among equal counts the row met first. | **Settled.** `aStoredZeroIsNoEntryOfThePartner` (a matrix by its arrays, with stored zeros: killed). `amongEqualRowsTheLowerOneAlsoOutOfOrder`: on a matrix that keeps the contract of `SparseCSC` (rows of a column ascending) the second mutant is the code; the initializer does not ask for the order, and on a column given as rows 0, 2, 1 the lower row is still the partner (killed). |
| 7 | low, a choice not recorded | The lower bound pays wherever it is finite, whatever it costs: 0.056 on a column in [−1e15, 5], where the upper bound would pay 2.8e-16; `partner` rounds its multiplier for the lower bound likewise (0.083). | **Open.** Confirmed on the code with the reviewer's numbers. `theCheaperBoundPaysForWhatIsRounded` (fails, two expectations); the doc of `aggregate` says it; §13.17, item 51 (j). Valid either way. |
| 8 | low, a test | The "two runs" of step 6 share a process and its hash seed: an order taken from a `Set` would agree in both. | **Settled.** The test's comment says what it shows and what it cannot; the code takes no order from a hashed collection (`used` and `vubs` are only looked up), and the tests that pin cuts in their order would show one from run to run. No test was added: one process cannot show it. |
| 9 | low, docs | Six sentences: (a) `MIRBase` "as `mirBases` returns it"; (b) the residue "of the size of a rounding"; (c) "where `c_j` is a double it is stored as it is"; (d) the cost of `aggregatedMIRCuts`; (e) "item 51 (h)" cited before it was written; (f) "none is taken from the functions". | **Settled.** (a), (b), (c), (d), (f) corrected; (e) is written. Two tests show what (b) and (c) now say: `aMultiplierThatDoesNotCancelLeavesTheRestToABound` (multipliers 0.25 and 1 on `−2c`: what is left is dropped for its price, or there is no aggregate) and `aProductTooSmallToCertifyIsStoredOnASideThoughExact` (2⁻¹⁰⁰⁰ stored as the double below or above, and no aggregate on a free column). |
| 10 | low, the registry | The order of the start rows reads `GomoryCuts.fractionSlack`, whose registry entry speaks of the Gomory window alone. | **Settled.** The entry says who else reads it. |
| 11 | low, a comment | The failing test of item 51 (a) cites HiGHS, whose absolute tolerance refuses that row too. | **Settled.** The comment and item 51 (a) say so: the expectation stands on the solver's own relative rule (§4.3). |

Beyond the findings. Point 3 of the report would have "the next farthest column is not tried"
(item 51 (h)) among the open findings rather than the readings: it has its failing test now,
`whenTheFarthestColumnHasNoRowTheNextIsTried`, beside the green one that pins what is built.
Point 7 (row CUT-21.1 has "both sides of an equality", the code gives both where each is
tight) is in item 51 (i). What the report says CUT-22 must know is in the notes section of the
group. The reviewer would take item 51 (c) first at the sweep, and notes that (f) multiplies
the exposure of item 50 (a) by the multiplier once the cuts are in the loop; none of (a) to
(g) removes an exact point, traps or hangs.
