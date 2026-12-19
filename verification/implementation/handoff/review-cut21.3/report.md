# Review of step CUT-21.3 (Opus 5.5 · high, 2026-12-18; 95,949 tokens, 11 tool uses, 3.3 min; read the step's own cut of the files, the bytes the step applies)

## Review of CUT-21.3 (`partner`, `side`, `coefficient`)

I found no critical findings: every side and multiplier `partner` can return gives a valid aggregate. There are two medium findings, both about rows that are refused or wasted. There are also two low doc findings and a test gap.

### Critical
None.

### High
None. The first medium finding meets the rubric's "healthy row refused where the specification wants it used". I rank it medium because it needs an x* that misses an equality by more than 1e-6·max(1,|rhs|).

### Medium

**M1. An equality is refused unless its cancelling side is tight. §6.10 admits it as "an equality or tight at x*".**
- Where: MIRCuts.swift, CUT-21.3 block, the line `guard let side = side(ofRow: i, upper: …), isTight(side, at: x) else { continue }`. The doc sentence "an equality that `x` satisfies always qualifies" carries the same condition.
- Cause: `isTight` is one-sided. When x* misses an equality, the side it violates counts as tight and the other side has the slack. If the cancelling side is the slack one, the row is skipped.
- Input:
  - base `c − 4z ≤ 0` (`a_base = +1`, column 0);
  - row 1 is the equality `−c + t = 0`;
  - x = (c 2, z 0.5, t 2 − 2e-6).
- The cancelling side is the upper one, `−c + t ≤ 0`, and its slack is 2e-6, above 1e-6·max(1,0).
- Expected: row 1, multiplier 1 (the spec admits any equality, and an equality always gives a valid aggregate).
- Actual: `nil`.
- This follows the row's own wording ("has a side, tight at x*"), which disagrees with the spec paragraph. The done-when's "an equality always qualifies" holds only within the tolerance.
- Validity is unaffected. The cost is lost aggregations on rows where the LP's feasibility tolerance, unscaled, exceeds 1e-6·max(1,|rhs|).

**M2. On a free column, the row with the fewest entries is chosen even when its quotient is not a double, and `aggregate` will refuse it. A row that cancels exactly is never offered.**
- Where: the `else { multiplier = abs(own) / abs(entry) }` branch together with the entry-count ranking. The doc itself says "`aggregate` gives a base only where it cancels exactly". That is how the exact model (`aggregate-model.py`, `aggregate`, `return None`) behaves; step 4 is not in these files.
- `partner` returns one row, so the aggregation stops on the inexact one.
- Input:
  - c free (column 0), z an integer in [0,3], t and u in [0,10];
  - base `c − 4z ≤ 0`;
  - row 1 `−3c + t ≤ 0` (2 entries);
  - row 2 `−c + t − u ≤ 4` (3 entries);
  - x = (2, 0.5, 6, 0), where both rows are tight and `columnToCancel` picks c (distance ∞).
- Actual: row 1 with multiplier fl(1/3) = 0.3333333333333333. δ = 1 − 3·fl(1/3) = 5.55e-17, not 0, and there is no bound to pay with, so `aggregate` gives nothing.
- Expected: row 2, multiplier 1, an exact cancellation.
- Fix direction (not a style point): on a column with no bound, rank rows whose quotient is exact (remainder 0) ahead of the others.

**M3 (design gap, no defect in the row as written). Nothing bounds the multiplier or the size of `a_row` relative to the row.**
- A tight 2-entry row `−1e-9·c + t ≤ 0` beats a 3-entry row `−c + t + u ≤ 0`. Its multiplier is 1e9, which puts 1e9 on t in the aggregate. The resulting cut is likely refused by the §6.7 cleaning, and the aggregation ends there.
- For comparison, from memory and not checked here: SCIP's aggregation separator caps the row factor (`maxrowfac`, 1e4).
- The spec says nothing about this. It is worth a line in §13.17 or a HiGHS comparison, under the owner's rule that HiGHS is the reference for such picks.

### Low

**L1. A doc sentence is false at tiny magnitudes.**
- The sentence: "rounded to a side where the quotient is no double".
- `quotientDownward` and `Tableau.quotientUpward` step "without asking" when q·y < 2⁻⁹⁶⁸ or q is subnormal, even when q is exact.
- Input: `a_base = 0x1p-970`, entry −1, c in [0,10].
- Expected per the doc: 2⁻⁹⁷⁰. Actual: nextDown(2⁻⁹⁷⁰).
- Harmless: δ keeps the wanted sign, since stepping only moves further to the safe side.

**L2. The test suite does not cover some guards.**
- Removing `multiplier > 0` survives every test. Only an underflow to 0 (for example `a_base` 1e-320 over entry −1e10, downward) would exercise it.
- The `own != 0` and `own.isFinite` guards survive, as nothing tests a hand-built base with a 0 or infinite coefficient.
- `entry.isFinite` is an equivalent mutant: `mirBases` already returns `[]` for such a row.

### Checked and sound

**The side.** For `a_base` > 0 or < 0, row entry > 0 or < 0, and row kind ≤, ≥, = or ranged:
- `upper = (entry > 0) != (own > 0)` picks the side whose ≤-form coefficient (`entry` upper, `−entry` lower) has the sign opposite to `a_base`.
- `side(ofRow:upper:)` returns `nil` where that side's bound is not finite, or where `mirBases` returned `[]` because of a non-finite entry. `.first` and `.last` map correctly when one or both bounds exist.
- `A3_positive_iff` (−a/r > 0 iff a·r < 0) and `A4_one_side` (exactly one of r and −r gives a positive multiplier) say what the doc cites them for.

**The rounding of the multiplier.** `δ = sign(a)·(|a| − m·|r|)`, so rounding down gives δ the sign of `a_base`. `downward = (own > 0) == hasLower` gives, in exact fractions:
- a > 0 with a lower bound: down, δ ≥ 0, matches S5a;
- a < 0 with a lower bound: up, δ ≥ 0, matches S5b;
- a > 0 with an upper bound only: up, δ ≤ 0, matches S5c;
- a < 0 with an upper bound only: down, δ ≤ 0, matches S5d.

This matches "lower pays for δ ≥ 0, upper for δ ≤ 0". Dropping δ·x_c ≥ δ·l for δ ≥ 0 is the right direction.

**Edge cases of the multiplier.**
- An overflow gives +∞ and is refused.
- `quotientUpward` at greatestFiniteMagnitude steps to ∞ and is refused.
- A downward underflow gives 0 and is refused.
- A subnormal quotient is stepped on the safe side.
- The returned multiplier can never be 0, negative or NaN: the inputs are positive and finite, and `> 0` rejects NaN.

**Test arithmetic** (`python3 -I`, `Fraction`, scratch script `/private/tmp/claude-501/s/522799068946/scratchpad/review/21.3/scratch/t.py`):
- `0.1 > 1/10` and nextDown(0.1) < 1/10; fl(1/3) < 1/3 and nextUp(fl(1/3)) > 1/3.
- All nine expectations of `theMultiplierIsRoundedToTheSideTheBoundPays` match the rule, and each δ sign is as the test asserts. 1/4 gives δ = 0.
- The rows of `roundingModel` are tight in doubles, including entry −1e-10, and the overflow test's second line keeps its first from being vacuous.
- The activities and slacks stated in the docs of `partnerModel` and `anEqualityQualifiesByOneOfItsSides` are right.

**Order of the choice.**
- Ties are broken explicitly by `(entries, row)`, so the result does not depend on the order of rows in `lp.a`.
- A row stored twice in a column is a broken `CompiledLP` and out of contract; even then the first occurrence is kept.
- `used` skips exactly its rows.
- `side.columns.count` counts the nonzero, finite entries.

**Tightness.** Validity rests on `A1_combine` for any multiplier ≥ 0, not on tightness, so the one-sided `isTight` is sound. It is sensible except for M1.

**Mutants killed** by the four tests:
- the side chosen by the entry's sign alone;
- the lower side for both;
- `used` ignored;
- tightness ignored, or required on both sides;
- most entries first;
- ties to the higher row;
- the multiplier to nearest;
- the rounding swapped for either sign of `a_base`;
- `hasLower` replaced by `hasUpper` (killed by c in [0,∞));
- the upper-only column taken to nearest;
- the `isFinite` guard removed.

### Not checked
- Step 4's `aggregate` in Swift (not in these files). M2 relies on its doc and on the exact model.
- The Lean proofs beyond the statements of A1, A3, A4 and S5a–d.
- How large the LP's primal infeasibility is at x* in practice, which sets how often M1 happens.
- The `denseMIP` helper's defaults, assumed to be xl = 0.
- `CompiledLP`'s handling of duplicate entries.
- Nothing was built or run.
