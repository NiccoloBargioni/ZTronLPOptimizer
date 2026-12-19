# Review of CUT-06.2 (`substituteLogicals`), Opus 5.5 · high, 2026-12-12

The reviewer's report as it came (152,357 tokens, 26 tool calls, 8.4 minutes; read-only on frozen copies). Its scratch programs are kept in `models/`: `harness.swift` (the code, the mutants, the test's assertions, the fuzzers), `check.py` (the exact checker).

Verdict: the arithmetic of CUT-06.2 is sound. In 420,000 adversarial cases, with both call orders and checked against exact fractions, no coefficient or constant was off by more than its recorded error. The new walk of the row reads the right row from `lp.aT` and matches the Lean model and its sign convention. The weak part is the test: it never reads a logical other than row 0 from a row that differs from it, never has a row with a gap, and never has a negative or rounding remainder in the error accumulation. So seven mutants that change behaviour survive (four in the walk, three in the shared adder); three of those make the bound false in the fuzz. I found nothing critical or high.

FINDINGS (most severe first)

1. medium · test gap · new/GomoryCuts.swift:1474-1477 (the walk of the row). Ran. These mutants survive `logicalShiftsAreSubstituted` and `structuralShiftsAreSubstituted` as transcribed:
- M9: reads row (i+1) mod m instead of row i.
- M19: always reads row 0.
- M16: `k` = position within the row instead of `rowIndex[p]`.
- M17: `values[k]` instead of `values[p]`.

Why they survive: every row in the test is dense, so position equals column; every logical read is row 0, except in `small`, whose two rows are identical.

Killing input: n = 3, rows [[1, 0, 1], [0, 3, 5]], terms (4, 2, false, 1) and (3, 0.5, true, 0), through `substituted(_:lp:)`.
- Expected: coefficient [-0.5, 6, 9.5], all errors 0, constant 2.
- M9 gives [2, -1.5, -0.5]; M16 gives [5.5, 9.5, 0]; M17 gives [-0.5, 2, 4.5]; M19 gives [1.5, 0, 1.5].

2. medium · test gap · new/GomoryCuts.swift:1412 (shared adder, `abs` on the addition's remainder). Ran.
- M14 (`abs` removed on the addition's remainder) survives both tests. Every addition remainder in them is positive (1 + 2⁻⁵³ ties down; 4 + fl(0.3) also leaves +2⁻⁵²).
- Killing input: rows [[0x1.8p-52]], n = 1, terms (0, 1, false, 0) and (1, 1, false, 0). Expected coefficient 0x1.0000000000002p+0 with error 0x1p-53; M14 gives error -0x1p-53.
- In the fuzz, M14 makes the bound false in 7,108 of 20,000 cases.
- The gap was already there for the constant in CUT-06.1; it now covers coefficients too.

3. medium · test gap · new/GomoryCuts.swift:1412-1414 (`sumUpward` replaced by `+`). Ran. Both survive both tests:
- M15: `+` in the error accumulation. The bound fails in 2,179 of 20,000 fuzz cases.
- M12: `+` when the product's and the addition's remainders are summed. The bound fails in 385 of 20,000 fuzz cases.

Killing input for M15: n = 1, rows [[0.1], [3]], terms (1, 0.1, false, 0) and (2, 0.3, false, 0). Expected coefficient 0x1.d1eb851eb851ep-1 with error 0x1.23d70a3d70a3ep-54; M15 gives error 0x1.23d70a3d70a3dp-54. I found no small hand-made input that kills M12; only the fuzz kills it.

4. medium · forward, for CUT-06.4 (shape, not validity) · new/GomoryCuts.swift:1474-1478. Reasoned.
- Each logical term puts γ·a_ik on every column of its row, the basic structural columns included. Any product that rounds (γ = 0.1 on 3x + y gives E_x = 2⁻⁵⁵), and any product below 2⁻⁹⁶⁸ even when exact (charged 2⁻¹⁰⁷⁴), gives E > 0.
- If that column is free, CUT-06.4 as written returns `.unbounded` and the whole cut is lost. Rows that touch a free column (for example a free objective-defining variable) will commonly be refused.
- This sits against the owner's rule that defences must not refuse healthy cases. Worth deciding before CUT-06.4 is built.

5. low · the code · new/GomoryCuts.swift:1470-1472. Reasoned.
- Unlike `gomoryRow`, there is no `precondition(lp.scaling == nil)`.
- Handed the scaled working copy, it would expand the rows of the scaled matrix against bounds and γ of the unscaled space, and give a silently wrong cut. Only "Assumes that `lp` is the problem the row was taken from" covers this, by implication.

6. low · the code and docs · new/GomoryCuts.swift:1473. Reasoned.
- A term whose column is n + m or above traps on an index of `colStart`, with no message.
- Neither the doc nor the precondition says that columns must be below n + m.

7. low · wording. Reasoned; the overflow behaviour traced by hand, not run.
- "Cost: O(Σ length of the rows of the terms)" leaves out the O(number of terms) scan of the `where` filter.
- "Read for the coefficients of the row and for nothing else": `lp.n` is read too.
- Known item (a) can now be reached from finite inputs for a coefficient: with γ = 1e200 and a_ik = 1e200 the coefficient is +∞ and its error NaN. The type doc speaks only of a γ or bound that is not finite. CUT-06.4 must test `isFinite`, not `E > 0`, because NaN > 0 is false.

ANSWERS

A. The bounds hold for the two steps together, in both orders, with no violation.
- Method: a Swift transcription with the code's own `addingProduct` FMA and two-sum, outputs as bit patterns, checked in Python `Fraction`.
- Cases: 20,000 + 3 × 100,000 general fuzz cases, plus 100,000 targeted ones (a structural term with γ = |fl(γ'·a)| cancelling a logical on one column, two logicals cancelling, products from about 2⁻¹⁰⁹⁴ to 2⁻⁸⁷⁰, subnormal γ). That is 420,000 cases, 0 violations, 0 non-finite outputs.
- The general fuzz also covered: up to 40 terms on a column, duplicate entries in rows, stored 0 and -0.0, reversed order in the transpose, ±0 for γ and bounds, coefficients of both signs.
- The checker is sensitive: mutants M6, M7, M8, M11, M12, M14 and M15 produced between 385 and 51,548 violations each.
- Overflow was not exercised (known item (a)).

B. The walk of the row:
- Correct read: "column" i of `aT` is row i, `rowIndex` holds structural column numbers, and the values are the matching entries.
- Duplicates: the public `SparseCSC.init` and `transposed()` keep them. Each is added separately, which is the sum semantics of `multiply`; fuzzed with duplicates, no violation.
- Explicit zeros: the product is exactly 0, the zero factor is exempt from the charge, and the addition is exact. They are harmless except with γ = ∞, which gives NaN (known item (a)).
- Out-of-order entries: harmless; only the order of the additions changes.
- A term column of n + m or more traps (finding 6).
- Finding (b) is unreachable for the pair in either order: if the counts differ, the precondition in `substituteLogicals` traps, whether it runs before or after `substituteStructurals`.
- Nothing is read besides `aT` and `n`.
- If `lp` is scaled, a_ik is the scaled coefficient, and nothing here guards against it (finding 5).

C. Every claim of the row is asserted, and every hand value is right in exact arithmetic:
- 0.1·3 → 0x1.3333333333334p-2, remainder 2⁻⁵⁵; 0.1·4 is exact.
- −2x − 2y ≥ −7 with constant −8 and no error.
- 4 + fl(0.3): addition remainder +2⁻⁵²; the true deviation is 7·2⁻⁵⁵, within the recorded 9·2⁻⁵⁵.
- The cancelled coefficient's exact value is hi − 3g = 2⁻⁵⁵.
- Structurals first: coefficient 1, error 2⁻⁵², deviation exactly 2⁻⁵² (the bound is tight). Logicals first: coefficient 1 + 2⁻⁵², exact.
- The identity at (3, 2) and (−1.5, 0.25) is exact dyadic (1 and 6.8125).
- "The same accounting" is asserted for the product remainder, the addition remainder and the γ·bound remainder.

D. Mutants: 19 run against the transcribed assertions of both tests; the unmodified copy passes all of them.
- Killed: M1 (sign at upper wrong, coefficients), M2 (sign wrong, constant), M3 (constant of a logical term left out), M4 (`>= n` changed to `> n`), M5 (product's error into a coefficient not stored), M6 (product remainder not recorded, coefficient), M7 (addition remainder not recorded, coefficient), M8 (underflow charge removed, coefficient), M10 (the row's bound used instead of the term's), M11 (`abs` removed on the product remainder), M13 (zero-factor exemption removed; killed by `twice2`), M18 (k always 0).
- Survived: M9, M12, M14, M15, M16, M17, M19 (findings 1 to 3). Killing inputs found and run for M9, M14, M15, M16, M17 and M19; M12 is killed only by the fuzz.
- "`sumUpward` replaced by `+`" was split into M12 (sum of the two remainders) and M15 (error accumulation).

E. The refactoring:
- `addToConstant` is the same arithmetic as before, operation for operation; the only change is the name `bound` → `factor`. The rest of the file and Tableau.swift are byte-identical.
- The `inout` copy in and out moves two Doubles; no array is copied, nothing is lost (−0 is preserved), and there is no exclusivity issue.
- Cost per logical term is the length of its row plus O(1), plus the O(terms) filter in each call.

F. Docs and Lean:
- All cited Lean names exist.
- `F3a_substitution_identity` covers logical terms through `contrib (.log i) = sgn·γ·A i k`, with `t = b − v` at upper, the code's sign convention.
- `F3_test_CUT_06_2` is the row's first case, with the same numbers and the same side (upper).
- `F3_test_CUT_06_2_remainder` leans on the 06_1 lemma for the tie going to even.
- Doc problems are findings 5 to 7; the other new sentences are true.

G. For the next steps:
- No order of additions makes a bound false; order changes only the width, as shown by both orders and reversed transposes in the fuzz.
- I know of no cheap order that is never worse (reasoned).
- The order is pinned by the doc, by the test helper (structurals, then logicals) and by the test asserting both orders' results.
- A coefficient that cancels to exactly 0 keeps its error in `coefficientError`, so CUT-06.3 must collect on error ≠ 0 too, as the row says.
- Recording more than is lost: remainders that cancel still count, and an exact product below 2⁻⁹⁶⁸ is charged 2⁻¹⁰⁷⁴. Both only widen the error, but they matter for free columns (finding 4).

NOT CHECKED
- The package tests themselves; the assertions were transcribed instead, and `denseMIP` is not in the frozen copies, so a dense stand-in was used.
- The overflow region and known item (a).
- Whether CUT-06.3/06.4 will call the steps in the order assumed.
- Lean was not recompiled.
- The size of the free-column refusals (finding 4) on MIPLIB.

Everything is in /private/tmp/claude-501/s/496794050816/scratchpad/review/CUT-06.2/work/: harness.swift (copy of the code, mutants, the test assertions, the fuzzers; modes `mutants`, `fuzz N seed [M]`, `cancel N seed [M]`, `kill`, `kill2`) and check.py (the exact checker).
