# Review of STB-04.5

Reviewer: one Opus 5.5 · high agent, read-only, 2026-12-08, on scratchpad copies of
`refs/steps/STB-04.5` (`Sources/ZTronLPNumerics/DoubleDouble.swift`,
`Tests/ZTronLPNumericsTests/DoubleDoubleTests.swift`), with the row and its "Built" text, the
notes of the step, §4.3, rows STB-04.6 and 04.7, the compile stub, the red and green runs, and
the two files of the package that hold a compensated sum of their own.
129,138 tokens, 14 tool calls, 8.1 minutes (quoted 130k and 5). It built and ran no Swift: its
numbers come from a model of the file and of the nine tests in Python, in exact fractions.

This file was saved by the session that built the step, from the reviewer's final message
(a sub-agent cannot write its report file). The text below the line is the reviewer's, with
only the indentation of the hand-back removed. What the session read again afterwards is at
the end.

---

## Review of STB-04.5 (`DoubleDouble.swift` and `DoubleDoubleTests.swift`)

The code is correct. I found no defect in it. The findings are test gaps and sentences that are wrong or imprecise.

**How I checked.** I built a Python model of the file and of all 9 tests in `work/`: `model.py`, `tests.py`, `rng.py`, `claims.py` and `dot2.py`. Exact arithmetic uses `Fraction`, and the fused multiply-add is modelled as exact then rounded once. I also replicated SplitMix64 and Swift's `Int.random(in:using:)`; the Lemire method is written from memory of the stdlib. The replication reproduces the red run exactly:
- 361 additions and 145 products round;
- the first rounding pairs are `2.183875503368403e+18 + -33.0` and `114954238.0 · -996441074.0`, the same as in `stb04.5-red.txt`.

The real code passes all 38 modelled expectations.

### Findings

**1. Test gap: no `CompensatedSum` test has a negative rounding error.** Two mutants survive all 9 tests (computed):
- **Line 52**, `low += error` → `low += error.magnitude`.
  - Every `twoSum` error that reaches `add` in the tests is ≥ 0 or NaN: +1 in `errorFreeSums`; 0 in `aSumOfProducts`; +x and +2^-60 in `whatTheLowPart`; NaN in `whatIsNotFinite` and `atTheTop`.
  - It is wrong: adding [1e16, −1, −1e16] gives +1 where the real code gives −1.
- **Line 58**, `low += error` → `low += error.magnitude`.
  - The product errors in the tests are +1 (`aSumOfProducts`), 0 (`errorFreeSums`), and −inf (`whatIsNotFinite`, which is NaN either way).
  - It is wrong: `addProduct(1e8+1, -(1e8+1))` followed by `addProduct(1e16+2e8, 1)` gives +1 where the real code gives −1.
- **Why the row's own test does not help:** the dot half of `errorFreeSums` uses no product rounding at all. 1e16 = 2^16·5^16 is exact, so the products 1e16, 1 and −1e16 are all exact and that half repeats the sum half. With `twoProduct`'s error forced to 0 it still passes; only L80, L93, L105, L119 and L123 catch that.

**2. False sentence (row, "Where exactness ends, each with its test").** The clause "or with a factor of zero" has no test.
- No test has a literal zero factor.
- The replicated product loop draws 0 zeros in its 4000 factors (bits 16…31). The sum loop draws 55, but it calls only `twoSum`.
- Surviving mutant (artificial): line 31 → `return (product, a == 0 || b == 0 ? 1 : (-product).addingProduct(a, b))`.

**3. Test gap: "below that it is the amount rounded" is shown only for a rounded amount of zero.**
- Surviving mutant: line 31 → `return (product, abs(product) < 0x1p-968 ? 0 : (-product).addingProduct(a, b))`. It passes L123 because that product is (1+2^-51)·2^-968, which is ≥ the floor. It passes L128 because the expected error there is 0 anyway.
- It is wrong: `twoProduct(x·2^-485, x·2^-484)` with x = 1+2^-52 has p = `0x1.0000000000002p-969` and an exact error of 2^-1073. The mutant returns 0.

**4. Sentence narrower than true, and ambiguous ("exactly when … at least 2^-968", doc line 25 and row).**
- **As a sufficient condition it is true, but the true floor is 2^-969.**
  - Argument: for |ab| ≥ 2^-969 the low bits satisfy lowbit(a)·lowbit(b) > |ab|·2^-106 ≥ 2^-1075, so the product's last bit is ≥ 2^-1074 and the error is a double.
  - Sampled: 191,387 pairs with |p| ≥ 2^-969, 0 inexact.
  - The first inexact case is all-ones mantissas, a = (2−2^-52)·2^-486 and b = (2−2^-52)·2^-485: p = `0x1.ffffffffffffep-970`, below 2^-969, and 2^-1075 is lost.
  - For comparison, a = b = (2−2^-52)·2^-485 gives p just under 2^-968 with an exact error of 2^-1074.
- **Read as "if and only if", it is false.** `twoProduct(0x1p-500, 0x1p-500)` is exact with |p| = 2^-1000.
- **"A factor is zero" needs a finite other factor.** `twoProduct(0, .infinity)` = (NaN, NaN).
- **twoSum's doc (line 10) has the same looseness.** "exactly as long as no operation in here overflows" fails for `twoSum(.infinity, 1)` = (inf, NaN), where nothing overflows. The next sentence covers this case.

**5. Incomplete or false sentence about NaN.** Affected: the doc at lines 39–41, the row's last exactness clause, and the notes' first trap.
- **"where a plain loop has an infinity" is false** when a term is NaN (the plain loop gives NaN) and for the terms [inf, −inf] (plain loop NaN).
- **A NaN can also come from finite terms with a finite plain sum, and no sentence says so.** `CompensatedSum` over [−3·2^970, largest] has value NaN while the plain loop gives 1.7976931348623155e308. The reverse order gives the finite number.
- **When this can happen.** It needs a term of exactly ±largest:
  - `shadow` overflows only if b + δ ≥ 2^1024 − 2^970, with |δ| ≤ 2^970 and |b| ≤ 2^1024 − 2^971;
  - that forces |b| = largest and δ = ±2^970.
  - A random search of 600k near-top pairs without ±largest found 0 cases.
- **For the later steps** it is unreachable, as the notes say.

**6. Sentence wider than true: "`CompensatedSum` is the Sum2 and Dot2 of Ogita, Rump and Oishi".** Affected: doc line 35, the row, and the notes' bound citation.
- `addProduct` computes `low = (low + r) + q`. The paper's Dot2 computes `s = s + (q + r)`.
- The two give different results in 4,961 of 20,000 ill-conditioned dot products (computed). Example:
  - xs = [-0x1.1a26f88742522p+0, -0x1.5675f6a68a3a0p+0, -0x1.a16fcd4758f59p+11]
  - ys = [-0x1.7abec53d1828ep+11, 0x1.ccb573d4948bep-25, 0x1.0p+0]
  - The paper's Dot2 gives 0x1.c23e6e6243e66p-44; this file gives …e67p-44, which is the correctly rounded value.
- So the paper's Dot2 bound does not literally apply. An analogous bound over 2n terms does (read, not run).
- Related wording: line 3 says "accumulated in double-double", but the pair is not a normalized double-double. After `errorFreeSums`, high = 0 and low = 1. This wording comes from the spec.

**7. False test comment, line 72: "Counted on the numbers, not on the function".**
- Lines 69 and 91 count `Int(sum)` and `Int(product)`, which are the function's outputs. They equal the numbers' own count only when L68 and L90 pass.
- A mutant returning a NaN or out-of-range sum would trap in `Int(_:)`, so the whole process crashes instead of failing one expectation (read, not run).

**8. Test-file header, lines 2–3: "Where a test says 'exactly' … the comparison is made in Int".** The row's "exactly 1" (`errorFreeSums`, L36 and L45) is compared as `Double == 1`. Only the two random tests compare in `Int`. This is a wording issue only.

### Tests: what can never fail
- L37, L46, L106, L136, L145, L162 and L172 call nothing in the file. They state premises.
- L73 and L94 cannot fail while L71 and L93 pass.
- The notes' "never red" list matches the red run exactly: 20 expectations passed against the stub (38 − 18).

### Fitness for STB-04.6 and STB-04.7
I found nothing beyond what the notes already warn about, plus finding 5, which is unreachable for solver numbers.
- Sum2-level accuracy (about eps·|r| + γ²·Σ|a·x|) is far below the `4·ulp` floor, so the "falls by a factor of 4" test is not disturbed.
- Products below 2^-969 lose at most about 2^-1075 each.

### Found sound
- **`twoSum`:** it is Knuth's algorithm, six operations, no branch (read). Error-free on the 2,000 random pairs and on the literals (computed). Every non-finite sum gives a NaN error (case analysis). The top-of-range example: sum = largest − 2^971 because the tie at 2^1024 − 5·2^970 goes to the even neighbour; `shadow` = largest + 2^970 rounds to inf; the other order gives −2^970, which is exact (all computed).
- **`twoProduct`:** it is `(-p).addingProduct(a, b)` as the row asks. Overflow gives the opposite infinity (computed). The values of L80, L119, L123 and L128 are all right (computed).
- **`CompensatedSum`:**
  - `high` equals the plain loop.
  - The results on 1e16 + 1 − 1e16, on the `aSumOfProducts` terms, and on the `whatTheLowPart` trace are right: low = x + 2^-60 rounds to x, so value = 0 and plain = −x (computed).
  - The NaN tests hold (computed).
  - It is `Sendable` with private parts, `package` access with a `package init()`, and the names match the row (read).
- **Comparisons and runs:** the 2^-968 floor matches `NeumaierSum.exactProductFloor`, which `dualBound` uses (read). The Farkas private sum is the same algorithm (read). Red run: 18 issues in 8 tests, with `anEmptySumIsZero` passing. Green run: 9 of 9. Counts 361 and 145 (computed and read). The "97 tests in 10 suites" and "81 s" figures are not in the folder, so I could not check them.
- **Test comments:** lines 24, 52, 77, 98, 115–116, 125, 135 and 175–178 are right (computed).

### Proposals
- Add a `CompensatedSum` test with errors of mixed sign, checked against an exact oracle on random non-integer doubles.
- Add a `twoProduct` test with a zero factor, and a subnormal-range product with a nonzero error (for example 2^-1073).
- Either state the floor as 2^-969 or say that 2^-968 is conservative.
- Either match the paper's Dot2 order or say "a Dot2 variant".

8 findings.

---

## What the session read again (2026-12-08), nothing run, nothing repaired

Recorded as 8 findings, 0 fixed. No line of `Sources/` or `Tests/` was changed after the
review; no test was added. The four mutants are the reviewer's, computed in its Python
model: none was run in Swift.

- **1, holds by reading.** The errors that reach `add` in the nine tests are +1, 0, +x, +2^-60
  or NaN, and the product errors that reach `addProduct` are +1, 0 or −∞. The author's sentence
  in the notes that the dot half of the row's test has only exact products is the same
  observation; `aSumOfProductsKeepsWhatEachProductRoundedAway` was added for it, and it has a
  positive error only.
- **2, holds by reading.** No test of the file has a factor of zero; the row's "each with its
  test" is false of that clause. The reviewer's count of zeros drawn (0 of 4,000) rests on its
  own copy of `Int.random(in:using:)` and was not checked.
- **3, holds by reading.** At 2^-968 the product of the test is at the floor, and the test
  below the floor expects 0. The reviewer's pair by hand: (1 + 2^-52)² · 2^-969 rounds away
  2^-104 · 2^-969 = 2^-1073, a double.
- **4, holds.** The argument was redone: the exact product is below 2^106 times the product of
  the two last-digit weights, so a product of at least 2^-969 has last-digit weights whose
  product is at least 2^-1074. The sentence of the file is a sufficient condition written
  with "exactly when"; `twoProduct(0, .infinity)` is (NaN, NaN) by reading.
- **5, holds by reading.** A term that is NaN, and +∞ with −∞, give a plain loop NaN, not an
  infinity. The NaN over finite terms follows from the step's own test
  `atTheTopOfTheRangeAFiniteSumCanHaveNoError`: the file says it of `twoSum` and not of
  `CompensatedSum`. That it needs a term of exactly the largest magnitude is the reviewer's
  argument, read and not recomputed.
- **6, holds by reading.** The file adds the product's error to `low`, then the sum's error;
  the paper's Dot2 adds the two errors together first. The reviewer's count of differing
  results (4,961 of 20,000) and its example were not recomputed. The same sentence stands in
  `Sources/ZTronLPCore/Model/FarkasCertificate.swift:28`, of the same sum, written before this
  step and not part of it.
- **7, holds by reading.** Lines 69 and 91 of the test file read the function's own `sum` and
  `product`; `Int(_:)` of a NaN traps.
- **8, holds by reading.** A wording of the header.
