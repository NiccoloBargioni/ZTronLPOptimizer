# Review of CUT-05.8 (`Tableau.Row`, `Tableau.wholeRow(ofBasicColumn:)`)

Opus 5.5 · high, as the row names; read-only, on frozen copies of `refs/steps/CUT-05.8` against
the step's start snapshot; 146,470 tokens, 19 tool calls, 6.9 minutes. Saved by the
orchestrating session on 2026-12-12 from the reviewer's final message (a sub-agent cannot write
its report file). The reviewer's scripts are in `models/` (`port.py`, a port of `addProduct`,
`renormalized`, `measuredDot` and `wholeRow` with an exact fma; `check1.py`, `check2.py`,
`zero.swift`).

**Verdict.** No defect in `wholeRow`. The row it builds satisfies W1 and W1b exactly. One real
test gap (finding 1). Findings 2 to 5 are low: wording, a slightly weak assertion, and two
mutants whose death the reviewer could not confirm without running the tests.

## Findings

1. **Medium, test gap: dropping a column when `entry == 0` alone survives every test.**
   - Mutant: in `wholeRow`, `if entry == 0 && low == 0 && error == 0 { continue }` becomes `if entry == 0 { continue }`.
   - Why the mutant differs only in one case: `renormalized` makes `value = fl(high + low)`. A sum of two doubles that rounds to 0 is exactly 0, so a nonzero `low` forces a nonzero `entry`. An `entry` of 0 is also finite. So the mutant differs from the code only on a triple `(0, 0, error > 0)`, a sum that cancelled with something lost.
   - Why it survives: no hand case has such a triple (the model with a solve that is off has errors of 0; in `anEntryThatIsNotFiniteStaysInTheWholeRow` the dropped columns are exact zeros and the errors of +∞ sit on entries that are ±∞ or NaN, not 0). In the 40 LPs a `(0, 0, e > 0)` triple needs the double-double to cancel to exactly 0 after a loss, which essentially never happens with random real data, and no counter in the test shows it does.
   - The triple is reachable (checked in Swift doubles, `zero.swift`, and in exact Fractions, `check1.py`). Normal range: ρ = (1+0x1p-52, 0x1p-75·(1+0x1p-52), −1, −1) on the column (1+0x1p-52, 0x1p-75·(1+0x1p-52), 1+0x1p-51, 0x1p-104+0x1p-150): `measuredDot` gives `(0.0, 0.0, 0x1.0000000000001p-201)`; the exact coefficient is 2⁻²⁰¹+2⁻²⁵⁴ ≈ 3.11e-61, not 0. Underflow: ρ_i = 1e-300 on a_ik = 1e-300 gives `(0, 0, 0x1p-1074)`; the exact coefficient is 1e-600. The mutant would drop such a term, and the row has no error that covers it.
   - Data needed: none of the models has it. The cost under the mutant would be below 1e-60·|x|.
   - Test that proves it: a tableau with a hand-made factorization so that ρ_i·a_ik underflows; assert that the row contains `(k, 0, 0, 0x1p-1074)`.

2. **Low, wording.** The `Row` doc says a structural entry is "`entry` the double nearest to the sum". That is true of `fl(high + low)`, not of the exact ρᵀ·a_k whenever `error > 0`. Counterexample: the case of finding 1 has an exact sum of 3.11e-61 and `entry` 0.0. What is true: `entry` is the double nearest to `entry + low`, and the exact coefficient is within `error` of `entry + low`.

3. **Low, wording.** The sentence "derive nothing from a row that fails (`GomoryCuts.shifted` answers `.notFinite`, CUT-05.11)" is in the present tense. Today `GomoryCuts.shifted(row: TableauRow, …) -> ShiftedRow?` takes the first design's row and has no `.notFinite` case. Related: the doc's general instruction ("test that every `error` and every `entry` is finite") does not mention `low`. That is sufficient for what `wholeRow` returns (a logical's `low` is 0, and a structural `error` is finite only when `rest`, hence `entry` and `low`, are). Once CUT-05.10 gives logicals a `low`, the sentence no longer covers that field.

4. **Low, assertion weaker than the row.** The identity check asserts `abs(left.value) <= left.bound`, while the left side as summed is `value + low`. Rounding to nearest is monotone, so |value + low| ≤ bound implies the assertion; the converse fails by up to ulp(value)/2. Separately, a test comment says "The 30 LPs of `tableauRowsMatchTheDenseComputation`", but the test uses 30 + 10 relaxations (40 LPs, 200 points). The asserted `points == 200` is right; the comment's count is not.

5. **Low, possible test gap: two listed mutants are killed only if the random data happen to contain a case, and nothing counts it.** Not claimed to survive.
   - (a) Own structural column forced to `(1, 0, 0)`. The hand cases all have exactly `(1, 0, 0)` on the own column, or are held only to 1e-12. The mutant dies only if one of the 125 structural rows in the 40 LPs has an own-column triple other than `(1, 0, 0)`.
   - (b) Other basic logicals left out (`where rho[i] != 0 && (position[n+i] < 0 || n+i == j)`). No hand case has a nonzero ρ_i on a basic logical that is not the row's own. `presentOnOtherBasics` counts structural and logical together, so the test does not show such an entry occurs in the 40 LPs.

## Answers A–G

- **A. Checked, holds.** The identity: `addProduct`, `renormalized`, `measuredDot` and `wholeRow` ported to Python with an exact fma; over 3,000 random LPs with mixed scales and ρ up to ±3e9 or down to 2⁻⁴⁰, and 15,000 points: 0 violations of A1 per entry, and 0 violations of W1b (|Σ(entry+low)·x + Σ(−ρ_i)·s_i| ≤ Σ error·|x_k| in Fractions). The leave-out rule: −0.0 is left out correctly; NaN and ±∞ always come with error +∞, so they stay in; a ρ_i that is NaN or ±∞ satisfies `!= 0`, so it stays. The logical's sign and index are right. Both lists ascending, no column twice, the basic columns in. `basicColumn` is `j`; `value` is `basicValue[r]`; the precondition is right.
- **B. Checked, holds for `wholeRow`'s output.** Every nonzero ρ_i, NaN and ±∞ included, reaches a logical `entry`. Every non-finite product or sum gives a structural error of +∞; a stored 0 or 0·∞ is not skipped, because the product is NaN. A structural `low` cannot be non-finite while its `error` is finite. So no row passes the finiteness test while being untrustworthy. The caveat is the instruction's silence on `low` after CUT-05.10 (finding 3).
- **C. Checked, holds.** The evaluator's bound covers θ_k·x_k, (|entry_i|+|low_i|)·σ_i, error_i·(|S|+|S_low|+σ) and the outer sum's error. Recomputed exactly on the model (value 0, bound 0; without x₁, −5e-7 − 1.26e-23, bound 0) and on the 15,000 random cases: |value + low| ≤ bound always, at worst ratio 1.0, so the bound is tight and true. Sharing `addProduct`: the structural entries are compared bit for bit against `measuredDot` itself, a self-comparison; the identity check is independent of `wholeRow` but relies on `addProduct` being right; the exact port found no fault in it.
- **D.** Every claim of "Done when" is asserted, several more strongly than the row asks (40 LPs rather than 30; the left side exactly 0 where the row asks 1e-18; the version without x₁'s term held to 5e-7 within a relative 1e-9 and beyond its bound). Weak spots: only `|value|` is checked (finding 4), and the counts are lumped (finding 5).
- **E.** Killed by reading: other basic structural columns left out; `−rho` → `rho`; the logical index stored as n + i; `dot` with low 0; `value` taken from another position; the own basic logical left out. Survives: dropping on `entry == 0` alone (finding 1). Death rests on unmeasured data: finding 5.
- **F.** Findings 2 and 3. Everything else checked as true. The example "(1 − 5.6e-17, …)" in the `Row` doc differs from the specification's "(1 + 2e-17, 5.6e-17)"; neither was measured; as an `entry`, 1 − 2⁻⁵⁴ is not a double, so it can only be read as entry + low.
- **G.** Nothing that will trip the next steps. Caveats by design: `basicColumn` is a column of `[A −I]` (n + i for a logical) while `logical[].row` is the row i; tuples are not `Equatable`; nothing enforces the ascending order once the fields are mutated.

## Not checked (the reviewer's list)

The Swift tests were not run, so the 40-LP data behind finding 5 is unverified; `measuredDot` and `addProduct` beyond porting them; `denseTableau`, and the dense LU's behaviour on diag(1e-310); the measured figures in the comments (183 rows, 347 entries, 5.5e-27).

## What the session did with the findings (2026-12-12)

- 1: closed by `anEntryOfZeroWithAnErrorStaysInTheWholeRow` (`CutTests+ReviewGaps.swift`; a factorization of diag(2⁶⁰⁰, 2⁶⁰⁰), the entry 2⁻⁵⁰⁰: the dense LU refuses the reviewer's diag(1e300, 1) as singular). It is the only test of 71 that fails on the mutant (`handoff/redgreen-cut05/cut05.8-review-mutants.tsv`).
- 5: both mutants were run and die on the step's own tests (5a on `theWholeRowIsAnIdentity` and `anEntryThatIsNotFiniteStaysInTheWholeRow`, 5b on `theWholeRowIsAnIdentity`; same table). Not a gap.
- 2: open, a failing test in `CutReviewFindingTests` (`anEntryIsTheDoubleNearestToItsSum`).
- 3 and 4: handed to the author with CUT-05.10, the step that gives a logical its low part: the doc's instruction made true for a row after an elimination, the assertion on value + low, the comment's count. Open until that step is applied.
