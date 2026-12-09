# Review of STB-04.6 — `SimplexEngine.residualCorrection()`

Reviewer: one Opus 5.5 · high agent, read-only, 2026-12-08, on scratchpad copies of
`refs/steps/STB-04.6` (the step's two diffs, the files after and before, context files, the
Lean file, the three recorded runs and the two probe files). 219k tokens, 50 tool calls,
15.1 minutes. Started without asking, at the owner's word ("Run reviews without asking I'm
afk").

This file was saved by the session from the reviewer's final message (a sub-agent cannot
write it): the text below the line is the reviewer's, unchanged. The reviewer's Python
models, which it left in the scratchpad, are copied beside this file under `models/`. What
the session checked itself is in `NOTES.md` (section "The review of STB-04.6").

---

Review of STB-04.6 `residualCorrection()`: read-only. I ran no swift, edited nothing and ran no git command.

**What the Python covered.**
- (a) An exact (Fraction) model of the test oracle `sumRoundedAtTheEnd` and of `CompensatedSum` (twoSum/twoProduct as written).
- (b) Exact models of one correction step on 2×2 systems and on m×m unit upper-triangular bases. Residuals are computed exactly; ftran is modelled as LU/back substitution in doubles.
- (c) A model of `Scaler`'s geometricEquilibration on the Hilbert-8 matrix. It assumes presolve leaves that matrix unchanged.
- (d) Parsing of the two measured files.

Every Swift-level statement below is from reading, unless I say it was computed.

## Findings, most serious first

**1. The row's claim is false in general for doubles, and the next step's loop rests on it.**
Kind: design question / note for STB-04.7 (E). Computed, exact arithmetic on doubles, with my ftran model.
- **(a) Every reading, 2×2.** B = [[1,1],[1,1+2⁻⁵²]], x_B = 0, nonbasic logicals s = (1, 3.5). r = (−1, −3.5). The LU is exact (l = 1, u₁₁ = 2⁻⁵²). z₀ = fl(1 − 2.5·2⁵²) rounds. After one call r′ = (−1, −1): the residual falls only by a factor of 3.5. The floors at x = 0 are 4·2⁻¹⁰⁷⁴, so nothing was under the floor. DenseLU's singularity tolerance of 1e-11 would refuse this basis.
- **(b) Every reading, accepted basis.** U unit upper-triangular with −1 above the diagonal: all pivots are 1, so the factorization accepts it, and κ ≈ 2^m. With x_B = 0 and s uniform in [−1, 1] (10 seeds), the ratio ‖r′‖/‖r‖ is 0.18 at m = 53, 0.83 at m = 54, and 2.5 / 3.2 / 7.4 / 27 at m = 57–60. Above m = 56 the correction raises the residual. Starting from the computed vertex at m = 60, every row is under its floor (floor 128), yet one call raises ‖r‖∞ from 0.587 to 0.631.
- **(c) The test's per-row reading only, κ = 3.** B = diag(3, 1), s = (1, 2⁻²⁰⁰), x = (fl(1/3), 2⁻²⁰⁰(1+2⁻⁴⁰)).
  - Row 1: r = −2⁻⁵⁴, under its floor of 8.9e-16. δ is below half an ulp, so x₁ does not move.
  - Row 2: r = 5.7e-73, above its floor of 5.5e-76. It is corrected to 0.
  - ‖r‖∞ stays at 5.55e-17, a ratio of 1.0. Under the "attaining row" and "largest floor" readings this case counts as already under.
- **No 1×1 counterexample.** By argument, r′ ≤ |a|·½ulp(x′), which is far below r/4 whenever r is above the floor. Not checked exhaustively.
- **What the claim needs.** Roughly c·m·ρ·κ(B)·ε < 1/4. On the family κ ≤ 1.6e13, which is why it holds there.
- **To settle:** the owner decides whether 04.7 must guarantee "can only improve" (finding 2).

**2. The interface returns the residual before the correction, so the loop cannot see or undo a correction that hurts.**
Kind: note for STB-04.7 / design. Read and measured.
- Call k measures r_k and then applies δ_k. A loop "while it falls by 4, at most 3 times" therefore always applies a correction it never measures.
- When it discovers that δ_{k−1} raised the residual, it has already applied δ_k.
- Measured: a second correction raised ‖r‖ in 3 of 40 family runs (`after2 > after`) and in 25 of 39 disturbed runs (one line of that file is truncated).
- With finding 1(b) or T6, the raise can be large. `refine`'s rule "the pass can only replace an answer by a better one" is not kept by this interface alone.
- To settle: 04.7 keeps a copy of x_B and the best measured residual and restores it, which needs a residual-only evaluation that does not exist yet. Alternatives: split into `residualNorm()` + `correct()`, or return the residual before and after.

**3. A non-finite δ from a finite residual is written into x_B.**
Kind: defect, or design question under the owner's rule. Read; the overflow is by reasoning.
- Where: `after/SimplexEngine+Driver.swift:662-664`.
- The `isFinite` guard covers r but not δ. An accepted ill-conditioned basis makes ftran overflow. Example: the unit triangular U of 1(b) with m ≳ 1075 gives δ ~ 2^m·|s| = inf, then inf − inf = NaN downstream.
- Effect: inf/NaN lands in the basic values. The next call returns `.infinity`, the loop stops, and the non-finite values stay. The doc comment's own reason for the r-guard ("would put a value that is not a number into the basic columns") applies equally here.
- `computePrimals` has the same gap, but it is not a refinement whose contract is "do no harm".
- To settle: check δ with an O(m) finiteness test before applying it. Its test: a basis with an overflowing solve, which is red today.

**4. Test gaps: the row's own expectation is dead, and these mutants survive all 7 tests.**
Kind: test gap.
- **Line 306 cannot go red.** `alreadyUnder` is computed before the call and is true in 40 of 40 runs. This is confirmed by the green run of the demonstration test (line 323 is never red) and by `everyRowUnder=true` in the probe. Any implementation passes line 306, including one that wrecks x. The author's claim 1 is correct.
- **(a) Skip nonbasic structural columns** (`for j in 0..<n where pos[j] >= 0`). Survives (read).
  - On the family every nonbasic structural value is exactly 0: Hilbert bounds are 0, +∞ or −∞; free nonbasics are placed at 0; scaling keeps 0; implied-bound presolve is "(reserved)" in `Presolve.swift:121`.
  - So the doc's "basic or not" is never exercised. The disturbance moves basics only.
  - Test needed: a vertex with a nonbasic structural at a nonzero bound.
- **(b) Plain sum used to build δ, compensated sum kept for the returned norm.** Survives (measured plus reasoning).
  - Probe `plainAfter` ≤ 0.756·minFloor in every run, so line 341 holds.
  - On the disturbed vertex, a plain-residual correction leaves about the plain sum's error (~1e-16 to 1e-15), far below 1e-6·before (before ≥ 7.3e-7).
  - Design point: by the row's own floor, a plain-sum correction already reaches the floor on this family. No test can show what the compensated sum buys except the returned value.
- **(c) Apply only |δ_k| > 1e-12·(1+|x|).** Survives (read). It turns the correction off exactly in the near-rounding regime §4.3 is about. Family residuals are ~1e-16, disturbed ones ~1e-6.
  - Test needed: a disturbance of ~1e-12 relative, where before is about 1e3 to 1e4 times the floor.
- **(d) Turn `x_j == 0` into `|x_j| < 1e-30`.** Survives (read): there are no values in (0, 1e-30).
- **(e) Guard `hasFactor && factor.updatesSinceRefactor == 0`.** Survives (read). No test has updates > 0: every run, disturbed and family alike, has `updates=0`.
- **Killed (read; for 304 the measured numbers back it):**
  - Plain sum everywhere: line 304. The probe's |plain0 − r0|/r0 is at least 2.3% in all 40 runs, and plain0 is 0.0 at order 7 equalityFree primal.
  - Logical term left out or with the other sign: 304.
  - δ with the other sign: 361/362.
  - δ written by position instead of `head[k]`: 361/362/364.
  - Norm returned after the correction: 304.
  - `hasFactor` guard removed: 393. The test clears the flag while the factor is valid, so δ ≠ 0 and x moves.
  - `isFinite` guard removed, guard returning NaN, guard returning the partial norm, or guard on `norm.isFinite`: 411/412. `Swift.max` drops NaN, so the norm stays finite and x gets NaN.
  - First m−1 rows only: 304, since the attaining row is m−1 in 8 runs; also 362.
  - High part only: 304.
- **Equivalent mutants:** the norm of −r; `!isNaN` instead of `isFinite`. Every non-finite path through `CompensatedSum` ends as NaN: twoSum with an inf operand or sum gives a NaN error.
- **Never red in the red run:** 297, 306, 323, 329, 330, 341, 357, 364, 366, 393, 412. Of these, mutants can reach 341, 364, 366, 393 and 412; 306 is unreachable; the others only read the state before the call.
- **Tolerance `1e-9·before`.**
  - On the family it is tight: about 1e-24 absolute, which kills any plain sum.
  - On the disturbed and no-factor tests (before ~1e-6) it is about 1e-15 absolute. There a plain sum passes, as do a dropped twoProduct error and a Sum2-only variant. Those mutants are killed only by line 304.

**5. Trap for 04.7: an existing exact-equality test.**
Kind: note for STB-04.7. Read.
- `after/RefinementTests.swift:82` expects `stopped.primal == plain.primal` bit for bit. `plain` uses `skipRefinement`; `stopped` uses `stopInsideRefinement`, which throws at Driver:755 and restores `start.x`.
- A correction made in `refine` before `let start = …` (Driver:749) survives the stop and breaks line 82. A correction made after it is discarded on every rejected or stopped pass.
- The paths that end in `standOnUpdatedAnswer` set `hasFactor = false` (Driver:707-710, 796-797), so the call silently corrects nothing there. The caller cannot tell this from "corrected": nothing in the return value says so.

**6. Trap for 04.7: `.infinity` and `inf <= inf/4`.**
Kind: note for STB-04.7. Read.
- With `previous = .infinity`, a first return of `.infinity` satisfies `r <= previous/4`, so the loop "keeps falling" for its 3 calls. That is harmless, since nothing is corrected, but it reads as success.
- With NaN instead, `<=` is false and `>` is false, so the result depends on how the loop is written.
- To settle: test `r.isFinite` explicitly in 04.7 and stop when r ≤ the floor. §4.3 says "stops at the floor", and the function does not know the floor.

**7. An updated factorization passes the guard.**
Kind: design question (B). Read; the numbers are an estimate.
- With `hasFactor` true and `updatesSinceRefactor > 0`, the factor is B with an eta file that drops entries ≤ 1e-14 (absolute). That is T6's B′ ≠ B. The residual left behind is about 1e-14·|δ|, roughly 1e-14·κ·|r|. That fails the factor of 4 near κ ~ 2.5e13; Hilbert 10 has κ = 1.6e13.
- After `refine`'s pass is accepted, the factor has updates. `refine` refactors only at its start (Driver:701).
- No healthy case is refused by the `hasFactor` guard that I could find. In every place that clears the flag (Driver:707-710, 796-797, `loadBasis`, `installSlackBasis`) the factor is stale or absent, except the stop path, where skipping is wanted.
- The non-finite guard refuses a finite exact residual only at magnitudes ~1e307. Computed: `CompensatedSum` over (1e308, 1e308, −1e308, −1e308) gives NaN where the exact sum is 0, and the doc's −3·2⁹⁷⁰ twoSum case does the same.

**8. Trap for 04.8.**
Kind: note for STB-04.8. Read.
- `residualCorrection` is `internal` in ZTronLPSimplex. `runCrossover` (`Sources/ZTronLPInteriorPoint/InteriorPoint.swift:387-414`) lives in another module and cannot call it; it would need `package`.
- More important: the crossover already ends through `engine.run`, which calls `refine` at Driver:522-523 (optimal, no cutoff, no limit). Whatever 04.7 adds there is applied to the crossover vertex too, so 04.8 risks correcting twice or being redundant.

**9. False or too-wide sentences.**
Kind: false or too-wide sentence. Doc comment in `after/SimplexEngine+Driver.swift:624-644`.
- **"keeps what the products and the additions round away"** is too wide. The low part's own additions round. Computed: adding (2⁵³, 1, −2⁵³, 1, 2⁻⁶⁰, −1, 2⁵⁴, −1, −2⁵⁴) gives 0, while the exact sum is 2⁻⁶⁰. A product below about 2⁻⁹⁶⁹ also loses its error term. DoubleDouble.swift itself says it is "not exact in general".
- **"a plain sum returns its own rounding"** is imprecise. It returns the residual plus a rounding error of the same size or larger, and it can return 0: order 7 equalityFree primal has plain0 = 0.0 with r0 = 6.7e-16. Wording only.
- **"In exact arithmetic one step lands on the basic solution wherever x_B started"** omits two conditions T3 needs: `Injective B`, and that δ is assumed to exist and to solve Bδ = −r exactly (existence is never proved). It also omits "for the current nonbasic values x_N", which need not sit at bounds. T5 shows a singular B gives no determined step.
- **"(an iterate that is not, or a row sum that overflows)"** is incomplete. A single overflowing product does it too: in my scaler model this is the greatestFiniteMagnitude test's main route. The twoSum top-of-range case also produces it with a finite plain sum.
- **"would put a value that is not a number into every basic column"** is too wide.
  - It holds for a dense LU with reference-BLAS-style triangular solves, where a NaN spreads through multiplications by 0.
  - It does not hold for a sparse solve: for the slack basis B = −I under `.sparseQR`, a NaN in row i reaches only δ_i. That is a belief from the sparsity structure; not run.
  - Etas propagate only along their nonzeros.
  - An inf residual gives inf, not NaN, where no 0·inf occurs.
- **"which can be more than was there"** is true (T6 corollary).
- **"Only basic values move"** is true.
- **"the step of §4.3 with the other sign"** is true (T2, with b = 0).

**10. False or too-wide sentences in the tests.**
Kind: false or too-wide sentence (test comments). `after/RefinementTests.swift`.
- **Line 231, "the algorithm of Python's math.fsum".** It is Hettinger's msum, with an ascending naive final sum. `math.fsum` rounds the final sum correctly; this does not. Computed: for (6, 2⁻⁵³(1+2⁻⁵²)·… — the 8-term case in my run) it gives 0x1.4800000000002p-51 against fsum's …001p-51.
- **"right to a unit in the last place"** is supported by fuzzing but not proved. Over about 1.6M adversarial cases the worst error was 0.72 ulp; I found no counterexample.
- **Non-finite and underflowing terms in the oracle.** A non-finite term or overflowing product makes the oracle return NaN. `largest` (line 274) then drops NaN silently, because `Swift.max(worst, .nan) == worst` (from the stdlib's `y >= x ? y : x`; belief, not run). Any later test built on `largest` would read a NaN row as 0. Underflowing products (< about 2⁻⁹⁶⁹) are not exact in the oracle either.
- **Lines 278 and 347, "by a millionth of its size".** The code moves each basic by 1e-6·(1+|x|); a basic at 0 moves by 1e-6.
- **Line 403, "whose products are finite and whose row sums overflow".**
  - In my scaler model, 17 of 64 scaled Hilbert-8 entries exceed 1 (up to 1.6), so their products with the largest double overflow.
  - Rows 0, 2 and 3 (largest entry ≤ 1) do have finite products and an overflowing sum.
  - The test passes either way. This is unverified without running, because presolve is assumed to be the identity here.
- **Line 371, "has little to add".** Nothing checks it. The second call raises the residual in 25 of 39 disturbed runs, though only at rounding level.
- **Claim 2, "23 or so".** The measured file gives 25 of 40 runs with after > r0/4. The 40 runs are only 31 distinct states; for example, packing primal equals packing dual at every order.

**11. The `before > 1000·floor` guard is too weak for line 362.**
Kind: test gap (minor). Measured.
- It uses the largest floor, which is sound as a statement that the residual stands above rounding.
- But it does not make line 362 (after ≤ 1e-6·before) attainable. Attainability needs before ≳ 1e6 × (0.1–0.3·floor).
- It holds only because the measured before/maxFloor is at least 1.4e8 (min before 7.3e-7, max after/before 2.3e-10). A smaller disturbance would make line 362 fail for the right implementation.

**12. The Lean file.**
Kind: note (G). Read.
- The statements match the citations, with the gaps in finding 9.
- Additional gaps:
  - T1, T3 and T4 take δ as a hypothesis and never prove it exists.
  - The position↔`head[k]` mapping is not modelled; it is the ftran contract.
  - T7 covers structural columns only. The logical −I term is added outside it, which is trivial but not in the file.
- Nothing is stated more weakly than the doc comment claims, apart from the omitted `Injective` hypothesis.

## Found sound, and how I checked

- **Signs and position mapping.** By reading, against `computePrimals` (SimplexEngine.swift:538-548), `ftranColumn` (logical gives −e_i) and `DenseLU.refactor`, which puts −1 at `bp[k*m + (j−n)]`. ftran output k belongs to `head[k]`, and work[i] = −r_i solves Bδ = −r.
- **The `work` scratch array.** Every reader writes it fully first: grep over Primal:73/86, Dual:361/394, SimplexEngine:539/553. The early return after a partial write is harmless.
- **NaN and zero edge cases.** `Swift.max` with NaN cannot be reached behind the guard. Skipping x_j == 0 or −0.0 is exact.
- **m == 0.** It returns 0 with nothing changed, apart from an ftran on an empty array when `hasFactor` is set. That ftran is unverified, but `refine` guards m > 0.
- **Nothing stale.** `objectiveValue()` is computed on demand, and y, d, dse and devex do not depend on x. Only the copies `refine` makes (`start`, `updated`, `reached`) and `lastOutcome` hold the old x.
- **Claim 1.** Confirmed by the green demonstration test (lines 323/329/330 pass) and by the probe: updates=0, a fresh factorization gives identical numbers, and every row is under its floor in all 40 runs. The red run's only row-test failure is line 304, 40 times.
- **Claim 4.** Holds on the measured numbers (min relative difference 2.3%) for the whole-plain mutant; see finding 4(b) for the half-plain one.
- **Claim 3.** Holds as "within 1 ulp" in fuzzing (not proved). The oracle shares no code with `CompensatedSum`.
- **The reading of the row.** Every row under its own floor, structural terms only, is defensible: it is §4.3's definition (4·ulp(Σ_j|a_ij·x_j|)) and the strictest form of the escape clause.
  - Including the logical term only doubles the floor (probe `floorWithLogicalAtRow`), which changes nothing.
  - A reading with 4·ulp of the largest single term is not §4.3's. It might make the test fail on the family, since r0 reaches 2.6e-15 against an estimated ~1e-15 for that floor. I cannot check this without per-row data.
- **Whole simplex target.** Only RoundingFloorWarningFindingTests, LargeTermRowFindingTests and CheckedDualBoundFindingTests fail, and the four Refinement suites pass (read from `stb04.6-simplex-target.txt`).

Scratch models are in /private/tmp/claude-501/s/431498378189/scratchpad/rv/ (oracle*.py, claimE*.py, tri.py, scale.py).
