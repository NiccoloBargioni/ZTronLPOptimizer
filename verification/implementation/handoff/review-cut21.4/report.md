# Review of step CUT-21.4 (Opus 5.5 · high, 2026-12-18; 133,928 tokens, 17 tool uses, 5.7 min; read the step's own cut of the files, the bytes the step applies)

## Review of CUT-21.4, `MIRCuts.aggregate(_:row:multiplier:cancelling:lp:)`

I found no critical or high finding. I could not break validity: every stored number is on the side its theorem needs. There are two medium test gaps (a mutant that cuts off a feasible point survives the tests) and one low design note.

### Findings

**MEDIUM 1: the mutant `max(0, -lower)` → `-lower` on a coefficient's price survives every test, and it is unsound.**
- **Where:** `after/Sources/ZTronLPBranchAndBound/Cuts/MIRCuts.swift`, the line `price = Tableau.sumUpward(price, Tableau.productUpward(gap, max(0, -lower)))`, diff line 141.
- **Why the tests miss it:** no test has a column with a lower bound above 0. `pricedModel` uses lower bounds of 0 and −2, and the random pairs use 0 or [−3, −0.5]. So `-lower`, `abs(lower)` and `max(0, -lower)` give the same result on every input the tests use.
- **Why it is unsound:** for xl > 0 it charges `gap·(−xl)`, which is negative. The amount actually owed is `−d·xl`, with d = c − ĉ ≤ gap, so the charge is short by `(gap − d)·xl`.
- **Concrete input** (columns c, t, z; checked in fractions with the model's own code in `/private/tmp/claude-501/s/522799068946/scratchpad/review/21.4/scratch/mut.py`):
  - base `c + z ≤ −0.3`; row `−10c + 3t ≤ 3`
  - bounds c ∈ [0, 8], t ∈ [1, 8], z ∈ [−10, 10]
  - multiplier `(0.1).nextDown`, which is the multiplier `partner` gives here
- **Built code:** `0.29999999999999993·t + z ≤ −1u` (u = 2⁻⁵⁶), which is implied.
- **Mutant:** the right-hand side becomes about −5u. At the point (c, t, z) = (0, 1, −0.3), where both the base and the row are tight, the mutant's left-hand side exceeds its right-hand side by about 1u. The cut removes a feasible point.
- **Same gap in the residue branch:** `max(0, -lower)` is also untested with xl > 0 there. The residue mutant is harmless in practice because `above` equals δ whenever δ is exact.
- **Fix to the tests:** add a case with t ∈ [1, 8] (expected right-hand side 0, nothing owed), plus a case where the price would be negative.

**MEDIUM 2: storing the right-hand side to nearest instead of upward is a mutant that survives.**
- **Where:** diff lines 155–158 (`storedUpward(...)` of `b + multiplier·ρ + price`).
- **Why the tests miss it:** every unit test's `b + multiplier·ρ + price` is exactly a double:
  - 8.5, −2, −4, 8, 3, −1
  - 0 + 20u, 12u, 8u, 16u, 32u
  - 10·2⁻¹⁰⁷⁴, after the subnormal charge
- The random test compares slacks to 1e-9, about 10⁴ times coarser than a rounding at these magnitudes.
- **Example that would catch it:** base `c + z ≤ 0.1`, row `−10c + 3t ≤ 0.7`, multiplier 0.1, so `0.1 + 0.1·0.7` is not a double. Expect the stored right-hand side to be ≥ `Fraction(0.1) + Fraction(0.1)·Fraction(0.7)` and to equal the double above it.

**LOW 3: a free column refuses the whole aggregate, which can cut a chain short.**
- **Where:** diff lines 128–129 and 145–146.
- **Example:** a base with two free continuous columns c and w. Cancelling c with a multiplier that is not exact gives w an inexact coefficient, and `aggregate` returns nil, although the next step would have cancelled w.
- **Is there a weaker valid result?** In general, no:
  - For an inexact coefficient on a free column there is none in the one-double-per-column format (S8b, S8c).
  - For the cancelled free column, when its residue δ is a nonzero exact double (for example −4u from `1 + 0.1·(−10)`), keeping δ as the column's coefficient would be valid. But it leaves a free continuous column that step 1 of §6.10 disqualifies anyway.
- So this is not a breach of the rule that a defense must not refuse a healthy case. It is a representational limit; worth one line in the notes for CUT-22.
- **Related corner:** with coefficients below 2⁻⁹⁶⁸, an exactly cancelling column with one bound is refused, because the subnormal charge makes its sign "not known". This is irrelevant on real data.

### Checked and found sound

- **Validity, side by side:**
  - Coefficient on a column with a lower bound: ĉ = `storedDownward` ≤ c, price `gap·max(0, −xl)` (S1 + S3a, m = max(0, −xl)).
  - Coefficient with an upper bound only: ĉ = `storedUpward` ≥ c, price `gap·max(0, xu)` (S2 + S3b).
  - `gap = sumUpward(above, −below)` ≥ above − below ≥ max(c − below, above − c).
  - Residue: `below ≥ 0` with a lower bound pays `above·max(0, −xl)` (S4a/S4c); `above ≤ 0` with an upper bound pays `(−below)·max(0, xu)` (S4b/S4c); otherwise both bounds pay `max(−below, above)·max(|xl|, |xu|)` (S4d); otherwise nil.
  - Prices are summed upward. `addProduct(price, 1)` adds the double price exactly. The right-hand side is `storedUpward`. All of this matches the hypotheses of S6/S7.
  - Nothing is owed for xl > 0 (the lower-bound branch) or xu < 0 (the upper-bound branch): there `ĉ·x ≤ c·x` already holds.
  - Every `productUpward` factor is ≥ 0, which is that function's precondition.
  - Overflow (infinite gap times 0 gives NaN) ends in nil through `addProduct`'s error, never in a wrong base.
- **Theorems:** S1–S4d, S6, S7, A1, A5 and A7 say what the code needs. S7 treats every column as present in both lists (a = 0 or r = 0 where it is missing), which matches the merge. The bracket [below, above] comes from W3 of CUT-19 and the `Tableau` accounting.
- **Breaking it in fractions:**
  - The model's 30,000 cases are not the only evidence. I ran my own 20,000-case run in `/private/tmp/claude-501/s/522799068946/scratchpad/review/21.4/scratch/adv.py` (the model's code with an fma that tolerates infinities).
  - Inputs: subnormal and near-overflow coefficients, positive lower bounds, negative upper bounds, bounds of ±1e300, and multipliers from `partner`, to nearest, or arbitrary.
  - Result: 9,390 aggregated, 9,173 refused, 0 not implied.
  - The model's `aggregate` matches the Swift code branch for branch.
- **"Sign not known only below 2⁻⁹⁶⁸":** holds. A residue near 0 means fl(a + p) is exact (Sterbenz), so `rest` is 0, `gathered` is exact and `error` is 0 apart from the subnormal charge. With `partner`'s multiplier the residue has the sign of a bound the column has (S5a–S5d; the `downward` logic of `partner` is consistent with the side `aggregate` takes).
- **Merge:**
  - Columns ascend and a column in both lists is handled once.
  - An exact 0 is dropped (−0.0 too), whether it comes from a cancellation or from a downward-stored coefficient.
  - A base-only column is kept exactly.
  - The entry looked up in `lp.aT` and the side `(entry > 0) != (own > 0)` match `partner`.
  - The cancelled column never reaches the output.
  - A non-finite entry, or a missing side, gives nil through `mirBases` and `side(ofRow:)`.
- **Tests, unit arithmetic:** every figure in the comments is right in exact fractions:
  - 0.1 = 7205759403792794u; its `nextDown` = …793u; residues 6u and −4u
  - 3·m = …379u between …376u and …380u (spacing 4u); 3·0.1 = …382u
  - prices 20u = 5·2⁻⁵⁴, 12u, 8u, 16u, 32u
  - the subnormal case gives 10·2⁻¹⁰⁷⁴ ≤ 16·2⁻¹⁰⁷⁴
- **Mutants the tests kill:**
  - storing up where down is needed, and the reverse
  - `gap` replaced by 0
  - a coefficient price or the residue price dropped
  - the both-bounds branch removed
  - the exact-zero column kept as a term
  - `below ≥ 0` swapped with `above ≥ 0` (caught by `model(0...inf)`)
  - the lower and upper branches of a coefficient in the other order
  - `max(0, upper)` → `upper` or `abs(upper)` on a coefficient (caught by t ≤ −1)
- **The row's test:** its 1e-9 tolerance is honest. Prices are about 1e-13 and the rounding of the slacks is about 1e-12. It checks the identity and the column's absence, not the prices, and cannot fail for a mispriced bound. The other tests carry that. All 100 pairs give a column with a bound, so all 100 should aggregate.

### Not checked

- `quotientDownward` and `quotientUpward` themselves (CUT-21.3 and `Tableau`), and the proofs behind `addProduct`, `renormalized` and `sumUpward`: I took them as proved.
- I did not recompile the Lean, and I did not read S8, S9 or the E theorems beyond their statements.
- I did not run Swift. "The row's test passes 100 of 100" rests on reading the code, not on a run.
- One thing for CUT-22 to settle: the prices read `lp.xl` and `lp.xu`, so an aggregate built from node bounds is valid only in that subtree. The bound substitution has had the same dependence since CUT-19.
