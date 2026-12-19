# Review of step CUT-21.2 (Opus 5.5 · high, 2026-12-18; 87,173 tokens, 15 tool uses, 4.1 min; read the step's own cut of the files, the bytes the step applies)

## Review of CUT-21.2 (`MIRCuts.columnToCancel`)

**No critical or high findings.** The function only picks the next row to aggregate, so it cannot make a cut invalid. It does not trap on NaN, infinite or out-of-bounds values, and it refuses no row the specification wants used.

### Medium

**M1. Simple bounds only: a column sitting on its variable upper bound is chosen first** (after/Sources/ZTronLPBranchAndBound/Cuts/MIRCuts.swift:1313–1338; test MIRCutTests.swift:2122). This is the open choice the brief records, and the doc comment describes it truthfully.
- Input: x0 ≥ 0 with row `x0 − 3y ≤ 0`, y binary; c1 in [0, 4]; base `x0 + c1 + …` at x0 = 1.5, y = 0.5, c1 = 0.5.
- Actual: column 0. Its distance from the simple bound is min(1.5, ∞) = 1.5, against 0.5 for c1.
- Expected under the HiGHS reading: c1. x0 is 0 from its variable upper bound 3·0.5, so it would not be a candidate at all.
- Cost:
  - One of the 4 aggregation rows is spent cancelling a column that `mirCut`'s substitution already measures from u·y (CUT-19's tightness test is the same 1e-6).
  - Because "farthest first" ranks it ahead of genuinely interior columns, a path of 4 rows can run out before reaching the column that matters.
  - This bites on the flow models §6.10 names as the reason for MIR cuts (`a1c1s1`, the `aflow` family).
  - Cuts get weaker or go missing; no answer is wrong.
- HiGHS, checked on disk: the installed header `/opt/homebrew/include/highs/mip/HighsTransformedLp.h` keeps `simpleLbDist`/`simpleUbDist` apart from `lbDist`/`ubDist`/`boundDist`, with `bestVub`/`bestVlb` and bound types `kVariableUb`/`kVariableLb`. The aggregation separator reads `boundDistance(col)`.
- HiGHS, from memory (the .cpp is not on this machine): `lbDist`/`ubDist` are measured from the best of the simple and variable bounds at x*; a distance ≤ feastol is set to 0; and `HighsPathSeparator` skips columns with `boundDistance == 0` and prefers the larger distance.
- SCIP: to my knowledge `sepa_aggregation.c` also measures "bounddist" from the closest simple or variable bound. I am not certain of this.

So both references most likely do not cancel a column on its variable bound.

### Low

**L1. Neither `>=` mutant of the distance tests can be caught** (MIRCuts.swift:1335; test MIRCutTests.swift:2081).
- `strictlyBetweenIsMoreThanTheDistance` probes 5e-7 and 2e-6 only, never a distance of exactly 1e-6. `>=` for `>` in either `below` or `above` survives every test.
- Exact checks in Python:
  - `1e-6 − 0 == 1e-6`, so x = 1e-6 on c0 in [0, 4] tells `>` (nil) from `>=` (0) on the lower side.
  - `4 − (4 − 1e-6)` is not 1e-6; it is larger by about 1.4e-16. So x = 4 − 1e-6 is cancelled under both operators and cannot test the upper side.
  - The upper side needs bounds [0, 2e-6] at x = 1e-6: `2e-6 − 1e-6 == 1e-6` holds exactly. There both differences are exactly 1e-6, so that single input catches both `>=` mutants.

**L2. The registry entry names a constant that does not exist** (after/Sources/ZTronLPBranchAndBound/Constants.swift:195). The doc of `mirBoundDistance` mentions `mirMaxAggregation`. No such constant is in the frozen copy or in the project's `Sources`. It may be meant for a later step of CUT-21; as it stands the sentence points at nothing.

**L3. The cited §13.17 item 51 is missing.** Both doc comments cite it (MIRCuts.swift:1313 block, and the test doc above :2122). I found no item 51 in `SPECIFICATION-v0.2.md` or `NOTES.md` in the checkout. If the item is still to be written, this resolves itself.

### Checked and found sound
- **Agreement with the row and §6.10:**
  - "strictly between its bounds" is implemented as `x − xl > 1e-6` and `xu − x > 1e-6`, absolute.
  - "farthest from its nearer bound" is `min(below, above)`.
  - A free column gets `min(∞, ∞) = ∞` and comes first.
  - Ties keep the lower column: the comparison is strict, and `MIRBase` promises strictly ascending columns. Two free columns compare `∞ > ∞` = false, so the lower is kept.
- **A column with one infinite bound:** measuring it from its finite bound is the right reading. It is also the bound the substitution would use, since the other side cannot be substituted. A free column is the one that would disqualify the row (§6.10 step 1), which is why "infinite first" is the right priority.
- **Edge cases:**
  - A NaN value fails both tests. A NaN bound fails its own side, which is enough to skip the column.
  - An infinite x gives ∞ − ∞ = NaN and is skipped.
  - A value outside the bounds gives one negative difference and is skipped.
  - A fixed column cannot pass both tests.
  - A coefficient of 0 or −0.0 is skipped.
  - None of these traps. The only traps are the documented preconditions and an out-of-range column index, which is also a stated precondition.
- **Mutants that the tests do kill:**
  - `max` for `min`, by the expect at 2068's sibling `[2.5, 2.5]` and the row test.
  - Only `below`, by `[3.9, 1.3]`. Only `above`, by the row test.
  - `>=` in the comparison of distances, by the exact ties 1.5/1.5 and 2/2 and by two free columns.
  - Integer columns not skipped, by `bounded` (z at 2.5 would win).
  - The zero coefficient not skipped.
  - The handed-in flags ignored.
  - `||` for `,` in the guard, by `chosen(-1)` and `chosen(5)`.
  - Either guard half dropped.
  - Note: the first expect `[3.9, 1.3]` alone does not kill `max` (4.7 > 3.9 still picks c1), but other expects do.
- **Arithmetic of every test comment, in doubles:**
  - 4 − 3.9 = 0.10000000000000009; 1.3 − 1 = 0.30000000000000004.
  - 2.5 − 1 = 4 − 2.5 = 1.5 exactly.
  - 4 − (4 − 5e-7) ≈ 5.0000000007e-7; 4 − (4 − 2e-6) ≈ 1.99999999984e-6.
  - Every stated distance, bound and expected column is correct, including the variable-bound model (x0 = 1.5 = 3·0.5).
- **The diff** touches only the new block, the registry entry and the tests.

### Not checked
- The Lean files and `aggregate-model.py`: they cover CUT-21.3 onward, not this step.
- How CUT-21.3 calls this function (that the rows used and the flags are passed through).
- Whether the absolute 1e-6 suits columns with very large values. At x around 2³³ one unit in the last place is above 1e-6, the same caveat that the registry entry of `mirVubTightness` states.
- HiGHS's and SCIP's source code itself.
- Nothing was built or run.
