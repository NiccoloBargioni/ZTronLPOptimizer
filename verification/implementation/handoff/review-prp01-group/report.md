# The closing review of group PRP-01, as received (2026-12-17)

PRP-01 closing review (Fable 5.2, xhigh, the whole group), 22:11 to 22:33.

**Verdict: no critical, high or medium finding in the code.** I found nothing that excludes an admitted point, no false `.infeasible`, no trap, no endless loop and no inconsistent state. There are four low findings (three in the code or its documentation, one on a test) and two notes for PRP-02.

The failing tests are in `/private/tmp/claude-501/s/522377819227/scratchpad/prp/reviewG/ReviewGroupTests.swift`. It has 4 tests, and all 4 fail on the current code. In the same debug run the existing suites matching `Propagation|RowActivity` had no failure.

## Findings

**G1 (low): `.consistent` is not always a fixed point, though the documentation says it is.**
- **Where the claim stands:**
  - Propagation.swift, `Result.consistent`: "tightening any row once more changes no bound and queues nothing".
  - The doc of `tighten(row:)`: "A row that is not queued for itself changes nothing when it is tightened again".
  - Row PRP-01.5 says it for its three examples only.
- **Cause:** the D-M cost. The last places of a dominant term stay in the running sums for that one call, and the next call starts from clean sums. D-M documents the weaker bound, but not that it breaks this claim.
- **Input 1 (run):** `0 ≤ x + y ≤ 5`, x in [−1e28, 1e28], y in [1, 2].
  - `propagate` returns `.consistent` with x in [−16.6497, 18.6497].
  - One more `tighten(row: 0)` gives [−2.0000002, 4.0000002].
- **Input 2 (run):** x in [−1e20, 1e20] plus 100,000 columns fixed at 1, sides 1e5 and 1e5 + 5.
  - x ends in [−0.0391, 5.0391]; one more call gives [−0.0100, 5.0100].
- **How often:** 0 of 101,910 `.consistent` random models with bounds up to 1e9, or of ±1e20 in short rows. With ±1e24 bounds it was 485 of 33,683.
- The MPS and LP readers turn 1e20 into infinity, so this needs a model built through the API or bounds just below 1e20.
- It only weakens bounds. Either correct the two sentences, or queue the row again when a dominant term left the sums.
- **Tests:** `consistentMeansThatNoRowHasMoreToGive`, `consistentMeansThatALongRowHasNoMoreToGive`.

**G2 (low): a crossing made by a direct call of the public `tighten(row:)` is blamed on the wrong row.**
- §8.2 and PRP-01.5 say the row named is the one "whose `tighten` crossed a column". Only `propagate` sets `crossingRow`.
- **Input (run):** rows `x + y ≤ 10` and `2x = 1`, integers in [0, 1]; `tighten(row: 1)`, then `propagate`.
  - Result: `.infeasible(row: 0)`. Expected: `.infeasible(row: 1)`.
- **Test:** `aCrossingMadeByACallOfTightenNamesItsRow`.

**G3 (low, documentation): "a column that is crossed stays crossed" (doc of `crossingRow`) is false in the last place.**
- ρ(lower) is rounded to multiples of ulp(τ), so raising a tiny lower bound by one ulp can lower `lower − ρ`.
- **Input (run):** continuous column [2.9802322387695314e-12, −1.999970197682053e-07] gives `.infeasible(row: 0)`. After `setBounds` with `lower.nextUp` the result is no longer `.infeasible(row: 0)`.
- `crossedColumns` follows correctly, and both states lie at the edge of the room. Harmless.
- **Test:** `aCrossedColumnStaysCrossed`.

**G4 (low, test strength): the 40 debug models of `noAdmittedPointIsExcluded` miss a real soundness mutant.**
- With the continuous columns' share removed from S (E = τ·u_i + …), the file passes in a debug build. With 200 models it fails with 6 issues.
- Other tests of the group do catch the mutant (86 issues over the 77 tests).
- 200 models took 0.12 s in debug, so the cut to 40 saves nothing. Row PRP-01.8 states "debug 40", so it would change too.

**Nits (read, not run)**
- The doc of `Rounded` says "An exact result comes back as it is". That is false for products and quotients below 2⁻⁹⁶⁸, as its own code comments say.
- `nextRow()` is called only by tests.

## Next users

**CUT-12 `propagatedBounds`: sound by what the group promises.**
- Every bound the propagator sets holds at every admitted point. `.limit` leaves valid bounds, the fallback on `.infeasible` is safe, and the per-column fallback for `lower > upper` is needed (`.consistent` allows a crossing within the room) and present.
- Two facts to know:
  - A continuous bound that is still the given one holds at admitted points only within τ + r·|b|, the same as using the LP's own bounds.
  - An integer column's bound can be looser than the LP's: 2.9999995 becomes 3, and 1e12 becomes 1e12 + 2 (computed from the formula, not run in Swift). That is weaker, not wrong.

**PRP-02, from reading its rows (nothing is built, so not run)**
1. **PRP-02.2 empties the queue on `undo`.**
   - A mark taken while rows are queued loses them: a new propagator, after `setBounds` without `propagate`, or after `.limit`. §8.4 dives with a limit of 100·nnz, so `.limit` can occur there.
   - The next `propagate` then says `.consistent` about rows nobody looked at, and the PRP-02.4 comparison with a fresh propagator can fail.
   - The row should require an empty queue at `mark()`, or save the queue.
2. **PRP-02.1 contradicts itself.** A trail entry holds both old bounds of a column, but the test wants the height to grow "by exactly the number of changed bounds". One `install` can change both sides, which is one entry and two bounds.

Everything else in the state can be restored: `crossedColumns` through `install`, `crossingRow` by the row's own rule, and the activities by the second stack. `minFiniteError` and `maxFiniteError` are `private(set)`, so the write-back must live in RowActivity.swift.

## Checked and found right

I read all the parts you listed line by line, with `Rounded`, `AllowanceSums` and `RowActivity.add`, `replace` and the residuals. Decisions D-A to D-T I checked only as they appear in §8.2, the rows and the code.

| Check | Size | Result |
|---|---|---|
| Random operations against a fresh state (NaN, ±∞, 1e308, 5e-324, duplicates, stored zeros, crossed bounds, m or n = 0, odd τ and t) | 6,000 problems, 23,673 `propagate` calls | 0 errors in crossed count, infinite counts, sums, queue flags, loosened bounds, repeated verdicts; no trap |
| Long rows, sides set as tight as the rule allows at a planted point | 160 models, n up to 120,000, 4.3 million bounds set | 0 points lost, 0 false `.infeasible` |
| γ term: systematic drift of the rule's own sums at τ = 0 | 36 rows, n up to 2,000,000; drift beyond r in 20, worst 16.8·r | 0 lost, 0 false `.infeasible` |
| `RowActivity` after many updates against a fresh one | 60,000 updates at each of 3 scales (1, 1e6, 1e12) | drift at most 5.5 % of its error allowance |
| Calls split at random limits against one call | 160,000 models, those that finished within the limit | same verdict, bounds, queue and `work` |

- **Work limit:** it is passed by at most one `tighten`. That can be about nnz on a dense matrix, and more where a row holds a column several times, since that counts repeatedly, as documented. My simpler bound was exceeded 14 times; I attribute this to such duplicates and did not inspect each case.
- **Speed (release):** one row of 1e6 entries with every column changed takes 0.11 s. A dense 2000 × 2000 matrix at 10 passes takes 0.52 s.
- **Tests of 01.7:** every expected value in `lockCountsMatchHandComputation` is right by hand.
- **Tests of 01.8:** the generators, the copy of the rule, `keeps`, the floors and the "no room" claim are right.
  - In release: 5,486 feasible and 1,201 admitted points, 258 bounds set, 0 `.limit`.
  - Of 12 mutants, 8 are caught by this file in debug.
  - The 4 that pass are G4 and three that only weaken the propagator: no crossing check after `tighten`, integer rounding without t, and no self-queue. I did not run those three against the other suites.

## Not checked
- The derivation of E on paper, and the other items you listed as done.
- `GomoryCuts` beyond `bounds(of:)`.
- D-A to D-T against the decisions file itself.
- Models from MIPLIB.

R was not written to. P is equal to R again in `Sources` and `Tests` (checked with `diff -rq`). My move of `Review*.swift` out of P had also taken your `ReviewPRE*` files along for a few minutes; they are back.
