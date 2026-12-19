# Review of step PRE-11.2 (Opus 5.5 at high effort, 2026-12-12)

The reviewer's final message, saved by the session as it came. Brief: `../brief.md`.

**Review of PRE-11.2: 0 critical, 1 high, 0 medium, 3 low.** The step can't stand as it is. The reduction is right and its own test passes. But in doubles the rule writes rounding where exact arithmetic gives a cost of 0. The rules after it then claim that a column improves forever on problems that have an optimum. Nothing in the suite is red for this: the author measured it, wrote it up as text in the report, and left the failing test out of the suite. The owner should decide which reading to build before PRE-11.6 puts P6 into `.all`.

## Findings

**F1 (high): a cost that should be 0 is written as its rounding, and a bounded problem is recorded as unbounded.**
- **Where:** `PresolveRules+FreeColumnSingletons.swift`, `freeColumnSingletons()` / `costAfterFreeSingleton`, together with rule 4 (empty columns) and P4 (dominated columns), which read the sign of the cost with no tolerance.
- **Example:** `min x + t`, `3x + 3t = 6`, x ≤ 5 with no lower bound, t free. The objective is 2 at every feasible point.
  - P6 writes c_x = 2⁻⁵⁴ and leaves x in no row with xl = −∞.
  - `Presolve.run` then gives `unboundedColumn == 0` under each of these rule sets: P6 with rule 4, P6 with P4, and `.all` with P6.
  - The same happens with the entry 7 and cost 1, and with the entry 10 and cost 0.3. With the entry 3 and cost 0.1 the cost happens to come out as exactly 0.
- **Consequence (read, not run):** `Simplex.swift` near line 882 turns this record, with a primal-feasible rest, into the status `.unbounded`. It is reachable from the simplex only once PRE-11.6 adds P6 to `.all`. Today `Presolve.run` with explicit rules already returns the false claim.
- **Planted family (author's measurement):** 12 of 300 runs record such a column. The other reading the author describes would fix 9 of the 12. The remaining 3 come from rounding in the data, and need a floor like the one in the empty-row check.
- **Test:** `findings/FreeSingletonRoundingCostFindingTests.swift`, two tests. It is red on the code with 6 issues; the log is `findings/run-on-code.log`.

**L1 (low): the planted test is looser than the row.**
- The row asks for the reduced objective to match the known one to 1e-9. `plantedFreeSingletonsAreRemovedWithTheirRow` checks 1e-9·(1 + |known|), and |known| goes up to 260.9, so it allows up to 2.6e-7.
- Measured over the 300 runs, the largest error is 5.7e-14 and none exceeds 1e-9 absolute, so the row's own bound holds. The probe is `mutants/probe-planted-objective-errors.swift.txt`.
- No red test for this: it is a weakness of the test, not of the code.

**L2 (low): a proof citation in the header doesn't cover the case it is cited for.**
- The header cites `two_in_a_row_costs` and `two_in_a_row_const` for a chain, where a firing leaves another column with one row.
- Both theorems assume `ajl = 0` and `alj = 0`, i.e. two singletons that are not in each other's rows. In a chain, alj ≠ 0, which is exactly why the second column became a singleton.
- The chain itself is right: it is `objective_preserved` applied twice, and `twoFreeSingletonsInAChainAreRemoved` checks it by hand. Only the citation is wrong. A wrong citation can't be expressed as a failing Swift test; the attempt is that hand test, which is green.

**L3 (low): item 4 of "What a later rule must keep" isn't addressed.**
- The item says a rule that changes costs must say which costs its own postsolve and the others' read. The header and the step's doc say nothing about `forcingDual` and `singletonClaim`, which read `original.c`.
- **Why it matters:** in the reverse walk, a forcing-row or singleton-row step that fired after P6, on a column whose cost P6 changed, is undone before P6's step. The P6 row's dual is therefore still 0 when that step computes the column's reduced cost from the original cost.
- This can't be tested at this step, because P6's dual postsolve is still a placeholder. It belongs to PRE-11.4.

## Gaps in the tests

- **G1: the constant's single rounding isn't tested.**
  - Mutant `mutants/M1-constant-two-roundings.diff` replaces `c0.addingProduct(quotient, rhs)` with `c0 + quotient * rhs`. All 176 tests of `PresolveTests` pass on it (`mutants/G1-whole-PresolveTests-on-mutant.log`).
  - The killing test is `mutants/FreeSingletonConstantGapTests.swift`, on `min t + 3`, `3t = 5`. It expects the constant `0x1.2aaaaaaaaaaabp+2`, which is also the double nearest 14/3; two roundings give one unit below.
  - It passes on the code (`mutants/G1-run-on-code.log`) and fails on the mutant (`mutants/G1-run-on-mutant.log`).
- **M2 is equivalent, not a gap.** Replacing `deactivate(column: j)` with `columnActive[j] = false` passes all 176 tests (`mutants/M2-deactivate-run-on-mutant.log`). `RowActivity.update` skips stored zeros, so the only activity it would change is that of the row that left.
- **Killed on reading, not run:** a fused cost replaced by two roundings, and a cost computed as `c − c_j·w/a`, are caught by the demonstration test's exact 2⁻⁵⁴. Recording the original cost is caught by the chain test's 2. Dropping the `columnCount`, stored-zero or `changed` updates is caught by the stored-zeros test. The constant-overflow guard is caught by model 4 of `aCostThatIsNotFiniteIsNotWritten`.
- **Redundant guard (read, not run):** `quotient.isFinite` can never be the deciding check, because an infinite or NaN q always makes the constant infinite or NaN, which is checked anyway.

## Confirmations

- **By run:**
  - The step's 6 tests and the whole `PresolveTests` filter are green: 175 tests, 176 with my probe.
  - On the planted family the reduced objective matches to 5.7e-14 at worst.
  - The 2⁻⁵⁴ value is as the author claims.
- **By reading, not run:**
  - The update formula, the constant and the decline-before-write pass are as the row says.
  - Row removal matches the pattern of P2: `rowActive` set to false and `columnCount` decremented.
  - No row bound is written, so P3's measure E and the empty-row check are untouched (item 1).
  - The free column has no bounds that can cross, so not calling `normalizeBounds` is sound.
  - The new step case is in every exhaustive switch (item 6), and `.boundsOnly` stays the identity (item 7).
  - The placeholder basis keeps one basic column per returning row (item 5).
  - The comment's bound `2⁻⁵³·|q·a_ik|` holds for a normal q. For a subnormal q the error is absolute, not relative; this only matters around 1e-308.
- **The author's decision to record the working cost is sound.** In the chain test the dual of the second row has to be 2/(−4) = −0.5 for d_t2 = 0. The original cost 3 would give −0.75. Row PRE-11.4's wording, "y_i = c_j / a_ij with the original cost", would be wrong in chains if read literally; the owner should be told before PRE-11.4 is built.

## Not checked

- The simplex end to end with P6 on: I did not edit `.all` and run the simplex tests, so the `.unbounded` status in F1 is read from code.
- The other reading of F1 (writing 0 when the cost is within the update's rounding of 0): not built.
- The Lean file was not compiled.
- Postsolve (PRE-11.3 to 11.5) and the MILP mode `.reduceMILP` were not looked at.
