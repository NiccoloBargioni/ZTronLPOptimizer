# Review of step CUT-21.5 (Opus 5.5 · high, 2026-12-18; 117,867 tokens, 10 tool uses, 4.3 min; read the step's own cut of the files, the bytes the step applies)

## Review of CUT-21.5: `aggregatedMIRCuts`

**Verdict:** I found no critical or high findings. There is one medium finding (a quality issue that makes the aggregation lose cuts in doubles) and three low ones (gaps in the tests). The loop, its counts, the validity argument and the four hand-worked tests all check out.

### Findings

**MEDIUM 1: a rounding residue on another column steers the aggregation.**
- **Where:** `after/Sources/ZTronLPBranchAndBound/Cuts/MIRCuts.swift` 1671–1674, where the loop hands the base to `columnToCancel` at 1326–1341.
- **What happens:** when the partner's multiplier is not an exact double, a second column that cancels exactly on paper keeps a tiny coefficient in the stored base. `aggregate` stores it at 1566–1586 as an exact double, so it is not 0. `columnToCancel` ranks columns by distance from their bounds, not by the size of their coefficient, so it can name that column next.
- **Concrete input:**
  - z is an integer in [0,3]; x1, x2 and w are continuous in [0,10].
  - Row 0 (the start row): `z − x1 − x2 ≤ −9.25`.
  - Row 1: `3x1 + 3x2 − 3w = 0`.
  - Point: z=0.5, x1=5, x2=4.75, w=9.75. Both rows are tight.
- **Trace:**
  - x1 is named first (5 from its bounds). `partner` gives row 1 with multiplier `quotientUpward(1,3)`, which is `nextafter(fl(1/3), 1)`.
  - x2's coefficient comes out as `−1 + 3m = 2⁻⁵³`, exact and above 0, so it is kept. I checked this with `Fraction`. The mirror case with the multiplier rounded down leaves `1 − 3m = 2⁻⁵⁴`.
  - **Expected (exact arithmetic):** x2 cancels with x1, and the next column named is w (0.25 from its bound), which a third row could cancel.
  - **Actual:** x2 (4.75 from its bounds) is named. Its only rows are already used, so the aggregation ends. If another row did hold x2, it would be added with a multiplier of about 1e-16, which spends one of the 4 slots and marks that row used.
- **Effect:** cuts are lost and slots wasted, never a wrong cut. This needs two columns with the same ratio of entries, where the ratio is not an exact double (entries of 3, 7 and so on). That is plausible in MIPLIB.
- **Cheapest fix, for the owner to decide:** skip in `columnToCancel` any column whose coefficient is at the size of a rounding relative to the column just cancelled. This belongs to CUT-21.2/21.4 as much as to 21.5.

**LOW 2: the `>=` mutant survives.**
- **Where:** test `aCutViolatedByNoMoreThanTheThresholdIsNotReturned`, against `MIRCuts.swift` 1668.
- **Why:** at 2+5e-7 the violation is 5.00000000069889e-7. That value fails both `> 1e-6` and `>= 1e-6`, so the test cannot tell them apart.
- **A point that would pin it:** a base `z ≤ 0.5` at z* = 1e-6. The cut `z ≤ 0` then has a violation of exactly 1e-6 in doubles: `0 − (−1·1e-6) == 1e-6`, which I checked. Its `mirCut` may still refuse a z* that close to its bound; I did not check that.

**LOW 3: the mutant "start row not in `used`" survives every CUT-21.5 test.**
- **Why it survives:**
  - In the chain model and the lot-sizing models the start row is an inequality whose only side never has the cancelling sign. `partner` takes the lower side, and the row's lower side is −∞.
  - In the lot-sizing models, the start row's continuous column is cancelled first and never comes back.
- **What it would protect:** an equality or ranged start row. Without it in `used`, `partner` could add the start row's other side and undo the start row.
- **Validity:** not at stake. Any nonnegative combination is valid, so `used` is about efficiency and the order of the search, both for the start row and for the rows added.
- **The other mutant:** "`used` not updated" is killed by `atMostFourRowsAreAdded`. At step 2 the row just added ties on entry count and has the lower index, so it is chosen and the chain cycles back to `z − c1 ≤ 0`.

**LOW 4: a test doc cites `E6_two_periods` for a cut the theorem does not state.**
- **Where:** `MIRCutTests.swift`, doc comment of `twoAggregationsThroughTheStock` (diff lines 261–271).
- **The mismatch:** the test checks the cut `y1 + y2 ≥ 1`. E6 proves `d1+d2 ≤ s0 + (d1+d2)y1 + d2·y2`, which in this model is `2y1 + y2 ≥ 2`.
- **Why it is only low:** E6 implies the test's cut for nonnegative integers, but the citation does not establish the cut that is computed. The `y1 ≥ 1` found one step earlier dominates `y1 + y2 ≥ 1` anyway. Only the citation is loose; the test itself is right.

### Checked and sound

- **The loop matches the row and §6.10.** It counts `mirCut` calls and rows added correctly on every path, with no off-by-one either way:

  | Path | `mirCut` calls | Rows added |
  |---|---|---|
  | Nothing to cancel at the start | 1 | 0 |
  | No partner / no aggregate after k additions | k+1 | k |
  | Limit reached | 5 (the last one after the 4th row) | 4 |

  The loop always terminates. The flags are computed once and passed to `mirCut` and `columnToCancel`, and the doc's cost line is right.
- **Validity:**
  - Each base is implied by the rows used and the column bounds. This follows by induction from `S6_stored_base_implied` / `S7_whole_step`. I read both statements: the multiplier is at least 0 and the residue is paid from a bound.
  - `mirCut` is valid for any base that holds.
  - `vubs` and `integer` carry the preconditions of `substituteContinuous`, and the doc states them.
  - A row used twice, including both sides of an equality, would still be valid.
  - As before, the cuts are valid for whatever bounds `lp` carries. If CUT-22 passes node bounds, the cuts are local. That is CUT-22's business.
- **Hand-worked cuts, redone in exact fractions:**
  - `theLotSizingCutOfOneAggregation`:
    - Row 1 gives δ=8, β=−1/4, f=3/4, so `s1/2 + y2 ≥ 1` with violation 0.75. δ=4 and δ=2 have lower efficacy; δ=1 is outside the window. Complementing y2 gives the same cut.
    - Row 0 gives `y1 ≥ 1`.
    - Row 2 gives `s2 + y3 ≥ 1` with violation 0.875, beating δ=4 (0.335) and δ=2.
    - The start order [0,1,2] is right.
  - `twoAggregationsThroughTheStock`: the second base is `−8y1 − x2 + s2 ≤ −4`. Because x2 is tight on its variable upper bound, `substituteContinuous` takes that bound before the simple one. That gives `y1 + y2 ≥ 1` with violation 0.5, as the test expects. With the lower bound instead, the cut would be `y1 + x2/4 ≥ 1`.
  - `atMostFourRowsAreAdded`: the multiplier is `quotientUpward(1,1) = 1` at every step. The final base `z − w ≤ 0` gives `z ≤ 0` with violation 0.5. It pins the limit from both sides: a limit of 3 fails at K=4, and a limit of 5 fails at K=5.
  - `whenTheFarthestColumnHasNoRowTheAggregationEnds`: the start cut is `z − 1.6c2 ≤ 0`, which the point satisfies (−0.35); the other divisors and the complement are not violated either. The base through c2 gives `z ≤ 0`, violated by 0.25.
- **The row's test, `aggregationFindsWhatOneRowCannot`:**
  - Its definition of "needs an aggregation" is honest. A cut that no single row implies, with the bounds and integrality, needs at least two rows. An unbounded answer counts as "not given by the row", and a `nil` counts as "given", which is the conservative direction.
  - `dropFirst` is right because the start row's own cut is the first element exactly when it is returned.
  - It fails with step 5's stub (nothing remains after `dropFirst`).
  - It also fails with an `aggregate` that returns the base unchanged: every such cut equals the start row's own cut, and the start row is its own variable upper bound in this model, so one row gives it.
  - The start-row-cut-dropped mutant is killed by the `far.count == 1` check in the threshold test.
  - A loop that does not stop on `nil` either hangs (no increment) or, if it tries the next column, is killed by the next-farthest test.
- **Readings (b) and (c):**
  - (b) Returning cuts uncleaned and possibly duplicated is consistent with `mirCut`'s contract and leaves the cleaning to CUT-22.
  - (c) The absolute 1e-6 violation is reasonable, since at least one integer coefficient is about 1 after dividing by δ. On rows with a right-hand side around 1e10 it is near rounding noise, but `Cut.clean`'s relative efficacy covers that.
- **Reading (a):** I am not certain what SCIP or HiGHS do, so I make no claim about them. My recollection is that SCIP's aggregation moves on to the next candidate column when the best one has no usable row. HiGHS uses a different, path-based aggregation.
  - §6.10's "the one farthest from them first" reads more naturally as an order to try, with a fallback, than as a single pick.
  - Trying the next column would cost about one `partner` scan per extra column, O(column entries), which is cheap. The gain would be more aggregations that reach a cut, as in the test's second bullet.
  - It is recorded as §13.17 item 51, so this is an observation, not a finding.

### Not checked

- I did not build or run anything. Whether the row's test actually reaches 10 of 100 (or 2 of 20 in debug) is unverified.
- I did not read the Lean proofs beyond the statements of S6, S7, E5a/E5b and E6.
- I did not read the internals of `aggregate-model.py`, `partner`, `aggregate` or CUT-20, beyond what the traces above needed.
- I did not check SCIP or HiGHS sources.
