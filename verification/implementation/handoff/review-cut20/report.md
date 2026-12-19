Closing review of group CUT-20 (rows CUT-20.1 to CUT-20.6). Reviewer: a Fable 5.2 · xhigh sub-agent, 2026-12-18, read-only, no build; 304,870 tokens, 44 tool uses, 17.6 minutes. It read the frozen files of the brief beside this report (`BRIEF.md`, `group.diff`): the checkout after the settlement of the five step reviews. The reviewer's final message, unedited:

CLOSING REVIEW OF GROUP CUT-20 (rows 20.1 to 20.6)

Verdict: no critical or high finding. No cut of `mirCut` removes an exact point of the problem in anything I could construct. 9 findings: 2 medium (both test gaps), 7 low (docs, test gaps, one spec note).

How I checked, since Swift was not built or run: I ported the whole chain to Python doubles (`substituteContinuous`, `substituteIntegers`, `relaxed`, `mirRow`, `divisors`, `bestRounding`, `complemented`, `complementationPass`, `point`, `cut(of:)`, with `addProduct`/`renormalized`/`sumUpward`/`quotientUpward`/`quotientDownward`; the fused multiply-add through exact fractions). The port reproduces the tests' worked numbers. Every validity check below is in exact fractions of the doubles. Scripts are in /private/tmp/claude-501/s/600476338267/scratchpad/review/group/scratch/ (mir.py, fuzz.py, fuzz2.py, big.py, sides.py, probes.py, noise.py, last.py).

Line numbers are of the frozen `after/` files unless a project path is given.

=====================================================================
FINDINGS
=====================================================================

1. MEDIUM (test gap). No test pins the rounding side of the right-hand side of the way back.
   File: after/Sources/ZTronLPBranchAndBound/Cuts/MIRCuts.swift:1103 (`guard let rhs = storedUpward(...)` in `cut(of:lp:)`).
   Mutant: replace `storedUpward` there by `storedDownward`, or by the sum to nearest. By reading, every test of the group passes.
   - Every pinned `cut.lower` is an exactly representable sum (3, −2, −19.25, −11.25, −1, −2).
   - `theCutIsEquallyViolatedInBothSpaces` compares to 1e-9, and its `cut.lower == direct?.lower` compares the code with itself.
   - The enumeration test allows 1e-7.
   Input: column 0 integer with xl = 3, xu = 8; `MIRRow(integerTerms: [(column 0, coefficient 0.1, complemented false, upper 5)], slackTerms: [], rhs: 2)`.
   - Exact side: 2 + 3·fl(0.1) = 2.30000000000000001665…
   - Expected and actual today: `-cut.lower == 2.3000000000000003`.
   - Mutant: 2.3 (the double 2.29999999999999982…), below the exact side, so a stronger cut than was proved.
   Other witnesses from scratch/probes.py: (G 0.7, L 3, rhs 1) gives 3.1 against 3.0999999999999996; (G 0.9, L 7, rhs 0) gives 6.300000000000001 against 6.3.
   Why it matters: this is the last number the chain stores and the one `U4_stored` needs upward. The coefficient's side has its test (`theCoefficientOfABinaryIsRoundedDownward`); the side has none. Same kind and grade as 20.2 finding 1.

2. MEDIUM (test). `mirCutsHoldAtEveryPointOfSmallMixedModels` is not strong enough to be called the validity test of the family.
   File: after/Tests/ZTronLPBranchAndBoundTests/MIRCutTests.swift:1828–1864; models from `mixedModel`, lines 38–100.
   - The models have every column with two finite bounds, integer bounds that are integers, and no two-entry row at 0. So none of the 12 (debug) or 30 (release) cuts has a variable-upper-bound term, a binary with a gain, a column reached by several terms, a one-sided column or a fractional integer bound. Flow covers through variable bounds are why §6.10 exists.
   - The threshold is 1e-7 and the oracle is an LP solve. It cannot fail for any rounding side; it sees only errors of order 1 in the formula on simple-bound rows.
   - §6.10 (spec line 1870) says "the largest violation … is not positive"; the test has `<= 1e-7`.
   - The only enumerated cut with a variable bound is the hand-built `2x − 4y + z ≤ 2`.
   What stands in for it now, from this review: exact-fraction vertex and ray enumeration over the port, zero invalid cuts in all three runs.
   - 78,000 random rows with every kind of column gave 47,112 cuts.
   - 12,000 fixed-charge rows gave 7,330 cuts; in 4,730 a binary is reached by several terms, in 2,530 a complemented binary has a gain.
   - 20,000 rows with integer ranges at 2⁵³ gave 12,597 cuts.
   The repair is models with `x ≤ u·y` rows in the enumeration.

3. LOW (docs: three sentences say more than holds). The quantification of what a tolerance does is wrong by the factor weight/δ and leaves out the dropped terms.
   a. MIRCuts.swift:1156–1160 (`mirCut`): "a `t` can be below 0 by E and the base missed by τ, and the cut can then be missed by `(E + τ)/(1 − f)`, at most 20 times as much (`T2_tolerance` …)".
      - `T2_tolerance` is about the divided row: its E is the shortfall of s/δ and its τ the miss of b/δ. In the doc's own E and τ the bound is (τ + Σ_kept w_k·E_k + Σ_dropped c′_k·E_k)/(δ·(1 − f)).
      - Input: z integer in [0, 3], x ≥ 0 continuous, row `z − 1000x ≤ 0.5` at (0.5, 0). `mirCut` gives `z − 2000x ≤ 0` (δ = 1, f = 0.5).
      - At (0, −1e-9) the base holds with room 0.499999 and the cut is missed by 2e-6: 2000·E where the sentence promises at most 20·E. `0.001z − x ≤ 0.0005` gives the same cut through δ = 0.001.
      - The doc of the open test `aPointAdmittedWithAToleranceIsNotCutOffByMoreThanThat` has it right ("c′·E … E·w/(δ(1 − f))"); the source doc does not.
   b. after/Sources/ZTronLPBranchAndBound/Constants.swift:135: "a cut's coefficients are at most 20 times the row's". True of the row divided by δ only; the example above has 2000 against 1.
   c. after/Sources/ZTronLPBranchAndBound/Cuts/Cut.swift:199–201 and 270.
      - Lines 199–201 say the relaxation "allows for … a point that the solver admits a little outside a row or a bound". 1e-9·(1 + |lower|) does not cover such a point in general (the three cases of the open finding; 2e-6 against 1e-9 above).
      - Line 270 gives another reason ("its numbers are quotients and sums of the row's, rounded"). `MIRCuts` rounds every number to the safe side, so rounding leaves nothing to allow for. By that reason a `.mir` cut would be treated as the cover cut in the same paragraph. The code follows §6.10 step 5; the stated reasons do not agree with each other or with the code.

4. LOW (doc false; cost for a caller who sets `mir`). "Until the cut loop separates them (CUT-22), nothing reads it."
   File: after/Sources/ZTronLPBranchAndBound/Cuts/Cuts.swift:20–22.
   - `isOn(.mir)` reads it, `anyFamilyOn` (line 91) reads that, and the search reads `anyFamilyOn`: project file Sources/ZTronLPBranchAndBound/BranchAndBound.swift:342 and :611.
   - Input: `BranchAndBound(engine: <an engine whose state is not a Basis>, cuts: Cuts(gomory: false, knapsackCover: false, mir: true))`.
   - Expected by the sentence: the search of `cuts: .none`.
   - Actual: the loop is entered, the root LP is solved once more by `Simplex(.dual, presolve: false)` (lines 349–359), `separate` returns nothing, the loop ends at 0 rounds, and those iterations and the time are in the result's cut summary. No answer changes.
   - `mirIsAFamilyThatIsOffByDefault` (MIRCutTests.swift:1872) pins `anyFamilyOn` as true for `mir` alone.
   For a caller who does not set `mir` I found no change (see "sound" below).

5. LOW (doc). `cut(of:lp:)`: "A column with one term has that term's coefficient, exactly", and `nil` is said for "a column with several terms".
   File: MIRCuts.swift:1052–1055 and 1061–1063; the code is 1114–1118.
   - A binary reached by one variable-bound product and nothing else takes the `else` branch: the product `−ω·bound` stored downward, not exact, and the `lp.xl ≥ 0` guard applies. This arises when the binary's own G is 0.
   - Input: `MIRRow(integerTerms: [], slackTerms: [(column 0, weight 0.1, .variableUpperBound(binary: 2, bound: 0.1))], rhs: 1)`.
   - With xl[2] = 0: the coefficient on column 2 is −0.010000000000000002, where the exact product of the doubles is −0.01000000000000000111…
   - With xl[2] = −1: `nil`, though the column has one term.
   - The code is right (W2 needs y ≥ 0 for any rounded product). The two sentences are not.

6. LOW (test gap). The `integer:` parameter of `mirCut` is used by no test.
   File: MIRCuts.swift:1177–1181; all nine `mirCut(` calls in the tests omit it.
   Mutant: `mirCut` calls `substituteContinuous` without `integer: integer`. It passes everything.
   Input: `x + t ≤ 2.5`, x integer in [0, 3], t integer in [0, 1] in `lp`, at (1.75, 0.75).
   - `mirCut(…, integer: [true, false])` should give `x + 2t ≤ 3` (t handled as continuous: valid, weaker).
   - The mutant gives `x + t ≤ 2`.
   - Both numbers are from the port.

7. LOW (test gap). The outward rounding of an integer column's bound on the way back is tested only against `point(of:)`, which rounds the same way.
   File: MIRCuts.swift:1028 (`point`), 1083 and 1086 (`cut`); tests MIRCutTests.swift:1744–1777 and 1604–1663.
   - `theCutIsEquallyViolatedInBothSpaces` compares the two functions with each other. `theWayBackTermByTerm`, the fixed-charge tests and the enumeration models have integer bounds on integer columns.
   - A single mutant in either place is killed. The same misreading in both (`lp.xu[j]` for `lp.xu[j].rounded(.up)`) passes every test and is invalid.
   - Input: x integer in [0, 3.5], base `x ≤ 2.5`, at 2.75.
     - Today: `−x̄ ≤ −2` with x̄ = 4 − x, back as `x ≤ 2` (port).
     - Pair of mutants: `x ≤ 1.5`, which removes x = 2.
   - One hand-worked case with xu = 3.5 in `theWayBackTermByTerm` closes it. The doc of `SubstitutedRow.IntegerTerm.complemented` warns of exactly this.

8. LOW (specification, a reading the step briefs do not name). Row CUT-20.6 has "steps 1–5 end to end"; step 5 of §6.10 (spec line 1859) includes "the cut is cleaned by §6.7".
   - `mirCut` returns the cut uncleaned with efficacy 0 (MIRCuts.swift:1164). The doc says so and the row's signature has no `minEfficacy`, so the reading is reasonable. It should be listed with the others.
   - Consequence for tests: `Cut.clean` on `.mir` is tested only on the hand-built `x₀ + x₁ ≥ 3`. No test cleans a cut that `mirCut` made.
   - `mirCut` can also return a cut that x no longer violates after the outward roundings. The doc's "up to rounding" covers it; only `clean`'s efficacy test removes it.

9. On the grades of the open findings (no new defect).
   - 20.1 finding 1 (points admitted with a tolerance): medium is right; see item 3 of the answers below.
   - 20.2 finding 3 (decimal sides at the window's ends), "medium or low": I would say low. The window is a filter of the heuristic, nothing of validity. Only a fraction that is exactly the decimal end is concerned.
   - 20.5 finding 1 (quadratic pass): medium now, to be judged again in CUT-22. One call is bounded, but `mirCut` takes no `WorkGate`, so a stop cannot end a call. The separator will make up to `maxCutsPerRound` rows × 2 sides × up to 5 aggregation states of such calls per round.

=====================================================================
ANSWERS TO THE SEVEN POINTS, AND WHAT I FOUND SOUND
=====================================================================

1. Validity end to end: sound. Each stored number, its side, and the theorem that needs it:

   | Step | Number | Side | Theorem |
   |---|---|---|---|
   | `variableUpperBounds` | u | upward | `V3_round_up`, `C4_vub_rounded` (needs y ≥ 0) |
   | `substituteContinuous` | rhs − Σ a·xl / a·xu | upward | `W1_weaker_side`, `W3_side_from_accounting` |
   | `substituteContinuous` | binary's own coefficient + Σ a·u | downward | `W2_coefficient_down`, `W4`, `W5` (needs y ≥ 0) |
   | `substituteContinuous` | other coefficients | exact | none needed |
   | `substituteIntegers` | L = ⌊xl⌋, U = ⌈xu⌉; coefficients ±a | exact | `I3`, `I4` |
   | `substituteIntegers` | rhs − Σ a·L / a·U | upward | `W1`, `W6_complement_after` |
   | `relaxed` | nothing computed | — | `R2_relax` (needs t ≥ 0) |
   | `complemented` | coefficient negated | exact | `K1_complement` |
   | `complemented` | R = U − L (guard 0 ≤ upper < 2⁵³) | exact | `K2_range` |
   | `complemented` | rhs − a′·R | upward | `K1` with `W1` |
   | `mirRow` | β̂, then f = β̂ − k | upward | hypothesis b/δ ≤ k + f of `D5` |
   | `mirRow` | k | exact | `D5` |
   | `mirRow` | â, then g = â − n | downward | n + g ≤ a′/δ, 0 ≤ g < 1 of `D5` |
   | `mirRow` | g − f down, 1 − f up, quotient down, n + share down | downward overall | `D3_coefficient_rounded` |
   | `mirRow` | w/δ up, 1 − f down, quotient up | upward overall | `D4_slack_rounded` |
   | `cut(of:)` | single-term coefficients | exact | none needed |
   | `cut(of:)` | side + ΣG·L − ΣG·U − Σω·xl + Σω·xu | upward | `U4_stored` (hρ) |
   | `cut(of:)` | a column's sum of several parts, or one product | downward | `U4_stored` (hg, hy: column ≥ 0) |
   | `Cut.init(atMost:)` | negation | exact | none needed |

   - The window guarantees 0 ≤ f < 1. The direction of every helper was checked in code and numerically: `quotientDownward`, both signed variants, `−sumUpward(−a, −b)` as a difference rounded downward.
   - sides.py: 36,045 accepted roundings, with magnitudes from 2⁻³⁰⁰ to 2³⁰⁰ and δ including 1/3, 0.1 and 1e-3. Every hypothesis of `D5` holds exactly, and no stored coefficient is above the formula's on the exact numbers.
   - sides.py: 40,000 accounted sums with cancellation; stored upward is never below and stored downward never above the exact sum.
   - The fuzzes covered all the inputs the brief listed: coefficients from 1e-9 to 1e9 and decimals, negative sides, a binary reached by several variable bounds and its own term, complemented binaries with gains, one-sided columns with ray checks, fractional integer bounds including ±1e-9 dirt, negative and infinite lower bounds of a column with a variable bound, `upper` at and around 2⁵³.
   - The 2⁵³ guard is right: if fl(U − L) < 2⁵³ the difference is an integer below 2⁵³ and exact. The flags of the returned `MIRRow` always belong to the row it was rounded from, because `best` is replaced only together with `row`.
   - Representation noise is covered: on `0.1x + 0.2y ≤ 0.3` the cut is `y ≤ 1` and the intended point (1, 1) is not cut off.

2. The way back: sound.
   - All five kinds have the right sign and the right side product, as `U1_integer` and `U2_slack`.
   - From the substitutions, a column can be reached by several terms only as the binary of a used variable bound. That is with its own integer term, with several bounds, or, where the caller's flag calls it continuous, with its own simple-bound term. Its `xl` is 0 in the `lp` the bounds were read from, so "not above, valid because the column is at least 0" holds in every case that can arise, and the guard refuses no healthy row.
   - By hand-built rows other columns can be reached twice; the guard covers them.
   - `Cut.init(atMost:)` gets ascending unique columns, so nothing is summed there and the negation is exact. A cut without a term is `nil`, which is valid even where the row proves infeasibility.

3. Points admitted with a tolerance: the grade medium is right.
   - It is not critical by your definition: exact points are never cut. It is the same exposure the Gomory cuts have. Project file Sources/ZTronLPBranchAndBound/Cuts/GomoryCuts.swift guarantees its cut "at every integer-feasible point of `lp` within the bounds the shift was made with"; its `relaxation` is the measured error of the derivation, and the fixed 1e-9·(1 + |lower|) is all it allows beyond that. A point E outside a bound misses a Gomory cut by γ_j·E in the same way.
   - The cover cuts are the only family with a margin for admitted points (`coverOracleFeasibility`, `T8_oracle`, `T10e_oracle`).
   - What MIR adds over Gomory is the distance from a variable bound, short by τ/|a_x| (`T1`), which nothing bounds.
   - Geometrically the kept-term cases are harmless: 2000·E on a cut of norm 2000 is a distance E. The dropped-term case (c′ = 1e9) is a point that is far from every exact point.
   - Smallest sound repair that refuses no healthy row: weaken by the measured error, with the theorem already proved (`T2_tolerance`, read on the divided row). After the rounding, add to the side, rounded upward,
         (τ + Σ over all continuous terms, dropped and kept, of |c′_k|·E_k) / (δ·(1 − f)).
     - E_k is the bound tolerance of the points to protect for a simple bound.
     - For a variable bound E_k is τ_row/|a_x|. That needs the row's a_x in `vubs`: the open CUT-19 finding `aVariableUpperBoundCarriesItsRowAndItsCoefficient`.
     - τ is the row's allowance as the oracle or the search has it.
     - Nothing is refused; a healthy row loses about 1e-9 times its coefficients over δ(1 − f). `z + 1e9·x ≤ 0.5` loses its cut, which is what the measured error says of it.
     - On the three cases of the open test: case 1 gets the margin 2e-8 against a miss of 1e-8, case 2 gets 2 against 1, and case 3 needs a_x.
   - The doc of `mirCut` should be corrected with it (finding 3).

4. The family: nothing behaves differently for a caller who does not set `mir`.
   - `Cuts.init`: every call site with labels compiles unchanged. I grepped Sources/, the benchmark target and Scripts/miplib/Sources: only `.default`, `.none` and labelled calls, and no unapplied reference to the initializer.
   - `Hashable`/`==` gain a field that is false in `.default` and `.none`.
   - The only `CutFamily.allCases` consumer in Sources/ is `anyFamilyOn`. Benchmark and runner use `.default`/`.none` and `GomoryRefusal.allCases`.
   - `Cut.clean` is unchanged for `.gomory` and `.knapsackCover`. `CutPool.precedes` ranks in declaration order, as its doc says. The `CutSummary` dictionaries need nothing.
   - README.md and HANDBOOK.md do not describe the cut options at all, so the doc comment of `Cuts.mir` is the only place a user would look; see finding 4 for its sentence.

5. Mutants.
   Killed:
   - a sign of any of the five kinds, a side product of any kind, and the binary's product on the way back: by `theCutIsEquallyViolatedInBothSpaces` (each kind occurs with nonzero bounds and points) and by `theWayBackTermByTerm` / `aSlackGoesBackOntoItsColumnAndItsBinary`;
   - `storedDownward` to nearest or upward: `theCoefficientOfABinaryIsRoundedDownward`. I checked its numbers: the exact sum is −0.25 − 5.55e-18 and the stored value is `(-0.25).nextDown`;
   - the lower-bound guard dropped: the same test, with the `signed` lp;
   - `mirCut` skipping the pass: `aSlackGoesBack…` (it would give `2x − 3y + 2z ≤ 4`) and the `direct` comparison;
   - the family left `.gomory`: three tests;
   - `clean` not relaxing `.mir`: `aMIRCutIsRelaxedAsAGomoryCutIs`.
   Surviving: findings 1, 6 and 7.
   `theCutIsEquallyViolatedInBothSpaces` can fail for each sign and product mutant. By design it cannot fail for a rounding side (1e-9), nor for an error that `point(of:)` shares (finding 7). The enumeration test: finding 2.

6. Docs.
   - All 54 Lean names cited in MIRCuts.swift and all those cited in the three test files exist in the two Lean files. I read every statement of MIRRounding.lean and the W section of MIRSubstitution.lean against what each is cited for: R1/R2/R4, M3/M5/M6a/M6b, D1 to D5, K1 to K5, U1 to U4, T1 to T3 say what they are cited for. The one mis-reading is of `T2` (finding 3a).
   - Recomputed and right: the pass's example `x̄₁ + 2x̄₂ ≤ 4.5` at (2.25, 1) (δ = 1 stays at 0.1118 both ways, δ = 2 goes from −0.237 to 0.1768, kept); the fixed-charge cut; `2x − 4y + z ≤ 2` and its three points of equality; the worked example of 20.2.
   - The headers of MIRCuts.swift and of the three test files are true.
   - False or overstated sentences: findings 3, 4, 5.

7. Specification: beyond the readings named in the step briefs, only finding 8. Steps 2 to 4 and rows 20.1 to 20.5 are as built: the efficacy in the substituted space, ties to the larger δ, the parts of the best divisor, the gain of 1e-9, column order.

=====================================================================
WHAT I DID NOT CHECK
=====================================================================

- Nothing was compiled or run in Swift. Every statement about test behaviour ("killed", "survives", "passes") is from reading the tests and from the Python port, not from a run. The measured counts in the brief and the test comments (4,932 comparisons, 30 cuts, 8.9e-16) are taken as given.
- The Lean files were read, not recompiled. Of MIRSubstitution.lean I read the W section and the signatures of C4, I7 and S3, not every proof.
- The port is mine: a defect I ported faithfully is checked, but one I mis-ported would not be. It matches five worked results of the tests. NaN and overflow paths were read in the Swift only, not fuzzed.
- The exact enumeration covered at most 3 integer and 3 continuous columns per row, a window of 5 values on one-sided integer columns, and rays in one and two continuous coordinates. Rays in integer directions were not checked.
- CUT-19's code was not re-reviewed line by line beyond the port and the fuzz; `variableUpperBounds` was modelled, not ported from a matrix.
- `Cut.clean` part 1 (small coefficients dropped or raised) on cuts that `mirCut` makes; the interplay with `maxDynamism` and the support limit.
- Timing of the pass (finding 20.5.1); `IntegerEnumeration` itself; `SearchTree`, `TreeSearch` and the incumbent rule with a MIR row in the LP (nothing calls `mirCut` yet).
- Node-local bounds and a `vubs` read from another `lp` than the one passed in: by reading only. They are valid as long as the binary's lower bound stays at least 0.
