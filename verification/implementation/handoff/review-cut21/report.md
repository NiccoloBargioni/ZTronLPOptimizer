Closing review of group CUT-21 (Fable 5.2 · xhigh, 2026-12-18; 295,124 tokens, 13.2 minutes). Read-only, on frozen copies of the checkout after the settlement of the five step reviews (`BRIEF.md`, `group.diff` beside this file; the reviewer's own models under `scratch/`). The report is the reviewer's final message, saved by the session. What became of each finding: `SETTLED.md`.

# Closing review of group CUT-21 (MIR, the aggregation of rows)

Read-only on the project; nothing built or run in Swift. No critical and no high finding: I found no exact point of the problem that a returned cut removes, and no trap or hang. 2 medium findings (both in the settlement's failing tests) and 9 low.

Scratch files, all mine:
- `/private/tmp/claude-501/s/522799068946/scratchpad/review/group/scratch/chain.py`
- `/private/tmp/claude-501/s/522799068946/scratchpad/review/group/scratch/probe.py`

Paths below are relative to `/private/tmp/claude-501/s/522799068946/scratchpad/review/group/after/`. `MIRCuts.swift` is `Sources/ZTronLPBranchAndBound/Cuts/MIRCuts.swift`; the test files are in `Tests/ZTronLPBranchAndBoundTests/`.

## Findings

### Critical
None.

### High
None.

### Medium

**1. The failing test of item 51 (g) pins one repair and fails under the repair its own comment names.**
- Where: `MIRCutReviewFindingTests.swift:541-543`, `aRoundingResidueIsNotTheNextColumnToCancel`.
- Input: the test's model, `z − x₁ − x₂ ≤ −9.25` and `3x₁ + 3x₂ − 3w = 0` at (0.5, 5, 4.75, 9.75).
- What the test asks: line 542 expects `next.columns == [0, 2, 3] && next.coefficients[1] == 0x1p-53`, so the residue must stay in the aggregate; line 543 then expects `columnToCancel(next) == 3`.
- Why it matters: only the repair "`columnToCancel` passes over tiny coefficients" can pass. The repair the comment cites (HiGHS drops a coefficient below 1e-9 from the aggregate, paid by a bound) gives `next.columns == [0, 3]` and fails line 542.
- Expected of the test: state the outcome only (the next column named is w, or the cut of the full chain is found).
- Line 540 also pins `multiplier == (1.0 / 3).nextUp`, which a repair of (e) or (f) may change.

**2. The failing tests of items 51 (b) and (c) cannot turn green by the natural repair (a new parameter).**
- (b) `MIRCutReviewFindingTests.swift:442-448`, `aColumnTheSearchBranchesOnIsFractional`: expects `startRows(lp: lp, x: [2 + 5e-7]).map(\.row) == [0]` on `z ≤ 2`, z in [0, 3].
  - The green row test `fractionalIsMoreThanTheIntegralityTolerance` (`MIRCutTests.swift:1992`) expects `.isEmpty` for the identical model and call.
  - A repair that adds an integrality parameter with default 1e-6 leaves the red test red; any change that turns it green breaks the green one.
- (c) `MIRCutReviewFindingTests.swift:459-466`, `aColumnOnItsVariableBoundIsNotTheOneToCancel`: calls `columnToCancel(base, x:, lp:)` with no `vubs`.
  - It can only pass if `columnToCancel` finds the variable bounds itself (O(nnz) per call), not if it is handed them as `mirCut` is.
- Expected: each states what should hold given the tolerance or the bounds as arguments, or its comment says the call will change with the repair.

### Low

**3. A validity mutant survives `aResidueOfUnknownSignNeedsBothBounds`.**
- Where: `MIRCutTests.swift:2512`; the code line is `MIRCuts.swift:1577`.
- Input: the test's own, c in [−2, 8], base `2⁻¹⁰⁰⁰·c + z ≤ 0`, row `−2⁻¹⁰⁰⁰·c + 3t ≤ 0`, multiplier 1.
- Measured in my port: the code stores a side of 10 units of 2⁻¹⁰⁷⁴. With `max(abs(lower), abs(upper))` replaced by `min(…)` it stores 4 units.
- The test accepts `0 < rhs ≤ 16` units, so the mutant passes. The least valid price here is 8 units (|δ| ≤ 1 unit times 8).
- `max(-below, above)` replaced by `above` passes too (both are 1 unit).
- Expected: `rhs == 10` units, or at least `rhs ≥ 8` units, plus a case with c in [−8, 2].

**4. Under-priced residues survive wherever the residue is exact.**
- Where: `MIRCuts.swift:1572` (`above` → `below`) and `:1574` (`-below` → `-above`).
- Every test's residue is exact (6u, −4u), so `below == above` and the mutants pass. They under-price only where the residue carries an error (products below 2⁻⁹⁶⁸).
- `:1574` with `max(0, upper)` → `upper` is the mirror of what `SETTLED.md` records as "not pinned" for the lower bound; I do not report it again.

**5. No test hands `integer:` to `aggregatedMIRCuts`.**
- Where: `MIRCuts.swift:1665, 1671, 1675`.
- A mutant that ignores the parameter (uses `lp.integerMask()`, or passes `nil` on) passes all 151 tests: no call in the three test files gives the argument.
- Input that would tell: `chainModel(links: 1)` with flags that make z continuous. Expected `[]`; the mutant returns the cut `z ≤ 0`.

**6. Two mutants of `partner` survive.**
- `MIRCuts.swift:1447`: `side.columns.count` → the row's stored entries, zeros included. No test row has a stored zero, though the doc says "entries that are not 0".
- `MIRCuts.swift:1448`: `(held.entries, held.row) <= (entries, i)` → `held.entries <= entries`. Equivalent while a column's rows come in ascending order in `lp.a`; nothing tests a matrix handed in otherwise.

**7. The lower bound pays wherever it is finite, whatever it costs.**
- Where: `MIRCuts.swift:1589-1594` (coefficients) and `:1441` with `:1571` (the residue, through `partner`'s choice).
- Input: `pricedModel` with c in [0, 8], t in [−1e15, 5], base `c + z ≤ 0`, multiplier `(0.1).nextDown`.
  - Actual: side 0.0555 (4u·1e15). Expected: about 2.8e-16 with the coefficient stored upward and paid by the upper bound.
- For the residue, c in [−1e15, 5]:
  - Actual: `partner` rounds down and the side is 0.083. With the multiplier 0.1 it is 2.8e-16.
- With t in [−1e9, 0] the side is 5.6e-8 where the upper bound pays nothing.
- Valid either way; a cut that needs less violation than the price is lost. Not recorded as a choice anywhere.

**8. The "two runs" check of step 6 cannot fail for what breaks determinism in Swift.**
- Where: `MIRCutTests.swift:2938-2945`.
- Both runs are in one process with one hash seed, so an order taken from a `Set` or `Dictionary` would be the same in both.
- The code has no such order (`used` and `vubs` are only looked up), so the claim holds by reading; the test does not show it.

**9. Sentences that say more than the code does.**
- (a) `MIRCuts.swift:12-18`, the doc of `MIRBase`: "one side of a problem row, as `mirBases` returns it". Since this group it is also what `aggregate` returns, which establishes the form too. Not updated.
- (b) `MIRCuts.swift:1474-1476`: the residue "is 0 exactly or of the size of a rounding". True for `partner`'s multiplier only. `aggregate` takes any multiplier above 0 and drops whatever is left for a price: base `c + z ≤ 0`, row `−2c + 3t ≤ 0`, multiplier 0.25 on c ≥ 0 drops `0.5·c` for nothing. Valid, but not "the aggregate without the column", and nothing checks it.
- (c) `MIRCuts.swift:1488-1489`: "Where `c_j` is a double it is stored as it is". False for a product below 2⁻⁹⁶⁸, which is stepped to a side though exact, and refused on a free column. Same kind as the settled 21.3 L1, corrected for `partner` only.
- (d) `MIRCuts.swift:1649-1650`: the cost line of `aggregatedMIRCuts` leaves out `partner`'s scan (every row that holds the column, each built as both of its bases) and `aggregate`.
- (e) `MIRCuts.swift:1632`: cites "item 51 (h)". The settlement and the brief name letters (a) to (g) only; item 51 is not yet in the specification file I could read. Check the letter when it is written.
- (f) `MIRCutTests.swift`, header: "none is taken from the functions". `aggregationCancelsTheColumn` (lines 2345-2351) takes the side, the multiplier and the slacks from `MIRCuts`.

**10. The reuse of the Gomory tie unit is recorded in the doc but not in the registry.**
- `GomoryCuts.fractionSlack` decides the order of the start rows (`MIRCuts.swift:1287`).
- Its registry entry (project `Constants.swift:52`) speaks of the Gomory window only. A change made there for Gomory reorders the MIR start rows silently.

**11. One comment in a failing test leans on HiGHS for something HiGHS would not do.**
- `MIRCutReviewFindingTests.swift:425-427`, item 51 (a): the row's slack as summed is 3e-5.
- HiGHS's rule as `highs-source.md` has it (within `feastol`, absolute 1e-6) refuses that row too.
- The expectation stands on the "relative to the terms" argument alone.

## The nine points

### 1. Validity end to end
No counterexample found.

**`aggregate`, number by number:**

| Stored number | Line | Side | Theorem |
|---|---|---|---|
| Multiplier (`partner`) | 1441-1444 | Down where δ is wanted with the sign of `a_base`, up otherwise, nearest on a free column | `S5a` to `S5d`; I checked the four cases of `(own > 0) == hasLower` |
| Coefficient, exact | 1583 | As is | — |
| Coefficient, lower bound finite | 1590 | Down | `S1_round_down`; price by `S3a_price_lower` with m = max(0, −xl) |
| Coefficient, upper bound alone | 1593 | Up | `S2_round_up`; price by `S3b_price_upper` |
| Coefficient, no bound | 1596 | `nil` | `S8b`, `S8c` |
| `gap` | 1588 | Up | hypothesis `U − D ≤ g` of S3 |
| Residue price, δ ≥ 0 | 1572 | Up | `S4c` first half, `S4a` |
| Residue price, δ ≤ 0 | 1574 | Up | `S4c` second half, `S4b` |
| Residue price, sign unknown | 1577 | Up | `S4d` |
| Right-hand side | 1608 | Up | `hBh` of `S6` and `S7` |

- Validity does not rest on `partner`'s rounding: `aggregate` reads the residue's sign again from `[below, above]`.
- The induction goes through. `S7_whole_step` asks of the base only that it holds at the point, which the previous step's conclusion gives. Prices accumulate inside the side, stored upward each time.

**Exact check (`chain.py`, my own port of lines 1422-1610):**
- 30,000 models; chains of up to 4 aggregations; any column cancelled, tightness not asked (a superset of the code's choices).
- After every step the stored base was checked in fractions against `start + Σ λ_k·side_k` within the bounds.
- 87,546 aggregations, 13,405 chains of length 4, 0 not implied.
- Five magnitude regimes: plain, 1e±30, 2⁻⁵²⁰, 2⁻¹⁰⁰⁰, 2⁵⁰⁰.
- The "sign not known" branch was taken 543 times; a cancelled column was back in the base in about 40,000 steps.
- Every result was well formed, finite, without a zero coefficient.

**`mirCut` on those bases:** by reading only (see point 2 and "not checked").

### 2. Interplay with `mirCut`
- Nothing in CUT-20's code assumes a base is a row. It reads `isWellFormed`, finite numbers, columns of `lp`, bounds and `vubs`; `aggregate` keeps all of that.
- A column whose variable-bound row was used and that came back is substituted by `u·y − t` as on any base: valid, since `x ≤ u·y` holds at every point.
- A coefficient of 1e-17 on an integer column:
  - As a divisor it gives β ≥ 2⁵² unless b′ < 0.25, so f = 0 and it is refused. It takes one of the six slots, the first if its x̄* is the largest.
  - For a normal divisor it gets G = 0 if positive, and about −2.2e-16 if negative (the formula's value is about −2e-17, stored downward). Valid; `Cut.clean` drops it.
  - Worked: item (g)'s model with x₂ an integer gives `z + 2⁻⁵³·y − (1 + 2⁻⁵²)·w ≤ −9.25`, hence `z ≤ 0`, violated by 0.5 and valid.
- A rare case: when b′ < 0.25 and no normal divisor gives a violated row, the tiny divisor can win. The cut is the base scaled by about 1e16 with its side floored, efficacy about 1e-17, and it passes `minViolation` because that test is absolute. `Cut.clean` rejects it. I did not construct an instance.

### 3. The choices
All seven are recorded in the doc of the function that makes them; the tie unit is missing from the registry (finding 10).

What they could cost on real models:
- **Simple bounds only (c)** is the costliest on lot-sizing and fixed-charge flow.
  - A production or flow column on its variable bound is named for being far from 0, and its 2-entry variable-bound row is the partner whenever the signs fit.
  - The result is what the substitution gives anyway, for one of the four additions. On lot-sizing the path reaches about two periods instead of four.
- **Next farthest not tried:** a continuous column held by the start row alone (overtime, backlog, a slack) ends the aggregation at once.
  - It is pinned by a green test (`whenTheFarthestColumnHasNoRowTheAggregationEnds`); HiGHS tries one more.
  - I would list it with the open findings rather than as a reading.
- **(d)** costs nothing where equalities are met to 1e-9, which is the case for balances.
- **(a) and (d)** bite from terms of about 1e9 on.
- **Fractional 1e-6, one-sided tightness, ties to the lower row, cuts twice:** no cuts lost.

### 4. Step 6's test
- It tests structure (sides, signs, merge, side of the row, the chain), not rounding.
- The continuous entries are mostly ±1, ±2, ±0.5, so most multipliers are exact; every price is at 1e-16 and the oracle reads 1e-7.
- The red run (the row's side left out, an O(1) error) shows it sees gross errors and that the count guard is not vacuous. 24 of 31 cuts tight at a point shows the oracle is near the cuts.
- It cannot see: a number stored on the wrong side, a price with the wrong sign or bound, the multiplier rounded the wrong way.
- The models have no free column and no integer column with an infinite bound.
- "Two runs": finding 8.

### 5. Mutants that survive
Findings 3, 4, 5, 6. I argued them from the code; none was run.

Equivalent and not findings:
- `:1562` removed;
- `:1599` removed;
- `:1530` without `isFinite`;
- `:1575` `&&` → `||` (the price is then infinite and the result `nil`);
- `:1588` `sumUpward` → `-` where the error is 0.

### 6. Docs
- Finding 9.
- The Lean citations in the group's docs say what they are cited for: `A1` to `A5`, `A7`, `S1` to `S8c`, `E1` to `E6`, read against `MIRAggregation.lean`.
- The registry entries are accurate.

### 7. The specification
Nothing contradicted beyond the named readings and items (a) to (g).

One note: row CUT-21.1 says "both sides of an equality". The code gives both only where each is tight, which is the one-sided tightness reading applied to an equality the point misses.

### 8. The settlement
- The 11 green tests are sound. I worked each expected value and its mutant by hand:
  - `theStartRowIsNotAddedToItself` (the mutant leaves `0 ≤ 0` and no cut);
  - `aLowerBoundAboveZeroIsOwedNothing` (the mutant gives a side near −5u, not −u);
  - `aMultiplierThatUnderflowsGivesNoPartner`, and the three mutants that cannot be told apart;
  - the four limit tests.
- Of the 7 failing tests, (d), (e), (f) are free of any one repair. (a) is acceptable (finding 11 is about its comment). (g), (b), (c) are findings 1 and 2.
- The corrected sentences I could identify from `SETTLED.md` are true: `isTight`, `minFractionality`, the cost of `startRows`, `partner`'s equality and stepping sentences, `aggregate`'s "nothing is dropped", the E6 note. I was not given the list of ten.
- Grades: none of (a) to (g) removes an exact point, traps or hangs.
  - I would take (c) first at the sweep.
  - (f) multiplies the tolerance exposure of item 50 (a) by the multiplier, without limit, once the cuts are in the loop.

### 9. What CUT-22 must know
- **Traps:** every entry point has `precondition(lp.scaling == nil)`. `Cut.clean` wants `x.count == lp.n`; this group accepts `≥`.
- **Flags:** compute them once and pass `integer:`. Otherwise `startRows` and each `aggregatedMIRCuts` call take O(n) for the mask.
- **`startRows`:** builds both bases of every row (two arrays a row) each round and sorts all tight sides before any limit applies. An equality with an integer column takes two of the `limit` places.
- **`partner`:** builds both bases of every row that holds the column and sums each. A dense column with long rows costs O(their entries) with allocations, up to four times per start row.
- **`mirCut`:** no `WorkGate`, and its pass is quadratic in the integer terms (NOTES: 800 terms, 7 s in debug). A base can be five rows long. Cap the base's length or look at the gate between start rows and between the steps of an aggregation.
- **Duplicates:** the same cut can come from two bases of one aggregation, from both sides of an equality, and from different start rows that reach the same aggregate.
- **Local validity:** `aggregate`'s prices, the substitutions and "binary" all read `lp.xl` and `lp.xu`. With node bounds in `lp` the cuts are local. Clean against the same bounds.
- **Cut rows:** if `lp` holds earlier cuts, they are start rows and partners like any row; there is no parameter to keep to the problem's own rows.
- **Cleaning:** the cuts come with efficacy 0. They can hold coefficients at 1e-16, any dynamism (item (f)), and the 1e-6 violation test is absolute, not relative to the cut's norm.
- **Chains that end early:** a rounded number on a free column, item (g), and a column without a partner.

## Checked and found sound
- `aggregate` and `partner` in exact fractions, as in point 1.
- Every line of the group's code, lines 1197-1685, for traps, hangs and non-finite paths:
  - the key of `startRows` is within `Int`;
  - NaN and infinite values of the point and of the bounds fall out by comparison;
  - the loop is bounded by 4.
- The merge of `aggregate`, the choice of side in `partner` and `aggregate` (the same expression), `side(ofRow:)` for rows with one side or a NaN side.
- The CUT-19 and CUT-20 code, read for assumptions about the base.
- The hand-worked expectations of the CUT-21.5 tests and of the settlement's tests.

## Not checked
- No Swift built or run; the mutants are argued, not executed.
- `mirCut` was not ported: its validity on aggregated bases rests on the reading in point 2, CUT-20's own review and step 6's enumeration to 1e-7.
- Lean not recompiled.
- `denseMIP`, `IntegerEnumeration.worstCutViolation` and `CompiledLP`'s ordering of `a` and `aT` were not read.
- The CUT-21.1 to 21.4 tests were read once and not recomputed number by number, except those named above.
- §13.17 item 51 itself is not in the file I could read.
- The tiny-divisor case of point 2 has no constructed instance.
