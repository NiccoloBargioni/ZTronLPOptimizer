# Review of STB-04.4

Reviewer: one Opus 5.5 · high agent, read-only, 2026-12-08, on scratchpad copies of
`refs/steps/STB-04.4` against `refs/steps/STB-04.4.start-34685040885d` (the step's diff of
`Sources/` and `Tests/`, the row with its "Built" text, §4.3, the red and green runs).
157,310 tokens, 30 tool calls, 6.5 minutes. It built and ran nothing.

This file was saved by the session that built the step, from the reviewer's final message
(a sub-agent cannot write its report file). The text below the line is the reviewer's, with
only the indentation of the hand-back removed. What the session read again afterwards is at
the end.

---

12 findings

1. **An answer that presolve accepts under a wider rule than the warning's check comes back optimal with a violation above 1e-6 and no warning at all.**
   - Where: `after/Sources/ZTronLPSimplex/Simplex.swift:230-234` (the `case .solved` branch and its comment), together with `Sources/ZTronLPCore/Model/PresolveWorkspace.swift:554-556`.
   - Severity: design question / defect at an edge.
   - Evidence: presolve accepts a row that has no active column left within `feasibility * (1 + rowShift[i])`, and `rowShift` is Σ|a_ij·x_j| of the substituted columns. The warning tests `tolerance * max(1, t)`, which is smaller once t ≥ 1. A point in the gap between the two is accepted by presolve, is "outside the rule" for the warning, and gets nothing.
   - Arithmetic in doubles: rl = 10 + 1.05e-6, so rl − 10 = 1.0499999998e-6. That is ≤ 1e-7·11 (presolve accepts), > 1e-7·max(1, 10) (outside the warning's rule) and > 1e-6.
   - Smallest input: x with xl = xu = 1, one row 10·x ≥ 10.00000105, `Simplex()` with defaults.
   - Expected, not run: optimal through `case .solved`, `violation.rows ≈ 1.05e-6`, no warning of any kind. With `presolve: false` the same model goes through `unscaledViolation`, a second run and a kept near miss, which carries its own warning. So the two settings disagree.
   - The comment "reported where the relative rule let a row pass" is not true here: presolve's rule let the row pass. The same gap exists for the large row: lower = 2e5 + 5e-8 is ≤ 1e-7·(1 + 2e12) and > 1e-7·2e12.
   - A test would assert that this record carries some warning (the rounding-floor one or another).
   - Verified by reading and arithmetic; the presolve path for this exact model (fixed-column substitution, then the empty-row check) was not run.

2. **The floor printed is never shown to be the named row's floor.**
   - Where: `after/Tests/ZTronLPSimplexTests/RoundingFloorWarningTests.swift` (all tests).
   - Severity: test gap.
   - In every test, the row the warning names has the same floor as row 0. Either there is one large row, or all the large rows have identical terms (`ofSeveralRows...`: three rows of ±1e12, all 2⁻¹⁰), or `balance` is row 0.
   - Surviving mutant: `let floor = original.roundingFloors(at: x)[0]`, or `.max()!`.
   - Also surviving: naming the row with the largest *relative* excess (excess / max(1, t)) instead of the largest absolute one. All the competing rows have equal t.
   - A test would use two rows of different term sizes where the smaller-term row is missed by more, and assert its name and its floor.
   - Verified by reading.

3. **The column allowance max(1, |x_j|), and the point-dependence of t in the warning's rule, are untested.**
   - Where: `after/Tests/ZTronLPSimplexTests/RoundingFloorWarningTests.swift`; every warning test uses x = (1, 1).
   - Severity: test gap.
   - Surviving mutants:
     - `guard excess <= tolerance else` in the column loop (the max(1, |x_j|) dropped);
     - computing the row allowance from Σ|a_ij| instead of `rowTermMagnitudes(at: x)`. At x = (1, 1) these are equal.
   - The Core test covers `rowTermMagnitudes` at [4, 4], but not the warning's use of it.
   - Verified by reading.

4. **No test shows that the call sites hand the solve's own tolerances.**
   - Where: `after/Sources/ZTronLPSimplex/Simplex.swift:233` and `:331`.
   - Severity: test gap.
   - The end-to-end tests use `Simplex(method, presolve:)` with default tolerances. The strict-tolerance case is tested only on `roundingFloorWarning` directly.
   - Surviving mutant: `tolerances: Tolerances()` at either call site, or `relativeRule: Tolerances()` in `solveReduced`.
   - A test would build `Simplex(tolerances:)` with primalFeasibility 1e-16 on `largeTermRow(lower: 1e-3)` and assert no rounding warning, with and without presolve.
   - The row's sentence "`solveReduced` hands its own" is shown by no test.
   - Verified by reading.

5. **`postsolved` is never exercised with a presolve that reduces.**
   - Where: `RoundingFloorWarningTests.aLargeTermRowEarnsTheWarning` (presolve false, so identity) and `postsolvedAddsTheWarningWhenHandedTheRule` (`.identity(lp)`).
   - Severity: test gap.
   - With an identity presolve, `outcome.x == x` and `pre.reduced == original`.
   - Surviving mutant: `Self.roundingFloorWarning(for: outcome.x, violation: violation, on: pre.reduced, tolerances: relativeRule)`. It would name the reduced problem's row index and name, and measure the rule on the wrong problem.
   - A test would solve, with presolve on, a model where presolve removes a row before `balance` and leaves `balance` for the engine, and assert the name `balance`.
   - Verified by reading.

6. **The default "infeasible, no violation, no warning" path through `postsolved` is untested.**
   - Where: `after/Sources/ZTronLPSimplex/Simplex.swift:792-797`.
   - Severity: test gap.
   - The only "no violation" test calls `roundingFloorWarning(..., violation: nil, ...)` directly.
   - Surviving mutant: pass the unmasked `primal.map { Self.absoluteViolation(of: $0, on: original) }` to `roundingFloorWarning` instead of `violation` after the `.infeasible`/`.omitted` masking. It would warn on an infeasible record whose end point is inside the rule.
   - The row's reading (2) is therefore not shown by a test.
   - Verified by reading.

7. **The numbers in the warning are checked by substring, so a wrong number with the right prefix passes.**
   - Where: `RoundingFloorWarningTests.swift` lines with `text.contains("0.001")`, `contains("\(1e-3)")`, `contains("\(2e-3)")`.
   - Severity: test gap.
   - Surviving mutant: `"exceeded by \(worst + floor)"`.
     - Case 1e-3: prints 0.0019765625, which contains "0.001".
     - Case 2e-3: prints 0.0029765625, which contains "0.002".
     - The floor 0.0009765625 still appears separately, so every expectation holds.
   - A test would compare the whole text, or match "exceeded by 0.001 " with its delimiter.
   - Verified by reading and arithmetic.

8. **For a non-finite coordinate, the warning's "inside the rule" is not `unscaledViolation`'s primal measure, and it is asymmetric.**
   - Where: `after/Sources/ZTronLPSimplex/Simplex.swift:679-682` (the doc at 664-665 says "the measure is `unscaledViolation`'s primal one").
   - Severity: defect at an edge.
   - `unscaledViolation` counts any non-finite x as violating everything (`Simplex+UnscaledCheck.swift:43-45`). The warning does not test `x.isFinite`, and the stdlib's generic `max(x, y)` is `y >= x ? y : x`, so a NaN is kept only in first position:
     - x_j = +∞ with xu = +∞: `max(xl − ∞, ∞ − ∞) = max(−∞, NaN) = −∞`, so the column passes. `maxViolation` also gives bounds 0, as `ViolationTests` already asserts.
     - x_j = −∞ with xl = −∞: `max(NaN, −∞ − xu) = NaN`, so the function returns nil.
   - Smallest input:
     - columns x ∈ [0, +∞) in no row, y and z fixed at 1;
     - row `balance`: 1e12·y − 1e12·z ≥ 1e-3;
     - point [+∞, 1, 1].
   - With that input, `roundingFloorWarning` returns a warning (rows 1e-3, bounds 0, both finite), where `unscaledViolation` would say (∞, ∞).
   - A test would assert nil for [+∞, 1, 1], as for [−∞, …].
   - Reachability: presolve parks unbounded empty columns at finite values (`PresolveWorkspace.swift:607-620`). I found no engine path returning ±∞, so this is not shown reachable.
   - Verified by reading (stdlib `max` semantics from its definition; not run).

9. **The row's reading (1) is too wide about stopped runs and kept near misses.**
   - Where: the row's "Built:" text, the sentence quoted below.
   - Severity: sentence.
   - The sentence: "a point outside the rule at any bound gets no warning whatever its violation (the point of a stopped run; a kept near miss, which has its own warning)".
   - Stopped runs: `postsolved` applies the warning to any status with a point. A run stopped in phase 2 (primal feasible) is inside the rule and does get the warning.
   - Kept near misses: a kept near miss is outside the rule on `reduced`. On `original` the row allowances are at least as large (substituted terms add to t), so it can be inside there and get this warning as well as its own.
   - The examples present as always outside points that can be inside.
   - Verified by reading.

10. **The row says `rowTermMagnitudes` is what "the relative rule reads too", but it is not.**
    - Where: the row's "Built:" sentence "`rowTermMagnitudes(at:)` (`package`, new: the sum of the magnitudes of each row's terms, which the relative rule reads too)"; also the doc of `rowTermMagnitudes`, `after/Sources/ZTronLPCore/Model/CompiledLP.swift:203-205`.
    - Severity: sentence.
    - `unscaledViolation`, the engine's relative rule, computes its own `rowTerms` inline (`Simplex+UnscaledCheck.swift:63-70`) and does not read `rowTermMagnitudes`. Only the step's re-implementation of the rule in `roundingFloorWarning` reads it.
    - So there are two copies of the rule that can drift apart; finding 8 is one point where they already differ.
    - The doc comment ("the size ... taken from") is true as a statement about the quantity; the row's "reads" is not.
    - Verified by reading.

11. **The red-run sentence names only the "no warning" expectations as never red, but other expectations were never red too.**
    - Where: the row's "Built:" text, "the expectations of 'no warning' pass against the stub too and were never seen red".
    - Severity: sentence.
    - Also never red, per `stb04.4-red.txt` (29 + 8 issues, which I counted against the expectations):
      - in the Core test: `floors.count == 4`, `rowActivity == 0`, and both sign-invariance lines 218-219 (equal trivially for a stub of zeros);
      - `with.warnings.first == "before"`;
      - `!text.contains("first") && !text.contains("third")`;
      - the status, primal and violation expectations of `aLargeTermRowEarnsTheWarning`;
      - `Presolve.run(lp).outcome == .solved`;
      - `absoluteViolation(...).rows == 2e-3`.
    - Several of these do kill mutants:
      - lines 218-219 kill `abs(a)·x`;
      - the threshold line 94 kills `>=`;
      - line 110 kills a dropped column loop;
      - line 111 kills a dropped row exit.
    - But they were never seen red.
    - Verified by reading.

12. **The warning path does about twice the O(nnz) work it needs, and it materialises every column and row name.**
    - Where: `after/Sources/ZTronLPSimplex/Simplex.swift:683-693`; `LPNames.row` at `CompiledLP.swift:62` and `:48`.
    - Severity: cost.
    - Common path (rows ≤ 1e-6): the guard is O(1), and the violation was already computed before this step. There is no added cost, and in `case .solved` the violation is now computed once instead of once per branch.
    - Warning path, after the caller's `maxViolation`, which is one `rowActivity` pass:
      - an O(n) column loop;
      - `rowActivity` again (O(nnz), one m-array);
      - `rowTermMagnitudes` (O(nnz), one m-array);
      - `roundingFloors(at:)`, which recomputes `rowTermMagnitudes` for all rows plus a mapped m-array, to read one element. `4 * terms[row].ulp` would do.
    - `names.row(row)` builds the whole lazy `Table`, every column name and every row name. That is the cost `LPNames`' doc calls "far too slow" for a large DSL model; it is paid once per warned solve.
    - Verified by reading; not measured.

Also at an edge, not counted separately: a row whose Σ|a_ij·x_j| overflows to +∞, or is NaN (a NaN or infinite coefficient times x_j), gets a floor of NaN, since the Swift `ulp` of a non-finite value is NaN (not run). The doc "4·ulp(Σ…)" and "a row with no term … four times the smallest positive double" are silent on this. A row whose term sum overflows is always "inside" (tolerance·∞), so the warning could print "nan" as that row's floor.

**Checked and found sound**
- `rowTermMagnitudes`: the sum is column-wise, with the same accumulation order as `unscaledViolation`'s `rowTerms`. A row with no term gives 0. Wrong length traps by precondition.
- `roundingFloors`: `0.ulp == leastNonzeroMagnitude`, so 4·that = 2e-323, exactly representable.
- Every literal checked with `python3 -I`:
  - 4·ulp(2e12) = 2⁻¹⁰ = 0.0009765625;
  - 4·ulp(3) = 2⁻⁴⁹; 4·ulp(12) = 2⁻⁴⁷; 4·ulp(8e12) = 2⁻⁸;
  - 1e-7·2e12 = 2e5 (1e5 inside, 1e6 outside);
  - 1e-16·2e12 = 1.9999999999999998e-4 (1e-4 inside, 1e-3 outside; "allows the row 2e-4" holds to rounding);
  - 2·1e-6 > 1e-6; 1e-3 > 2⁻¹⁰.
- The printed excess `worst` equals `violation.rows` for finite inputs: both come from the same `rowActivity(x)` and the same `max(rl − a, a − ru)`, and `Swift.max` returns an operand. Ties name the first row (strict `>`).
- m = 0, or rows with t < 10, can never warn (that needs 1e-6 < excess ≤ 1e-7·max(1, t)).
- An overflowed activity of −∞ against rl = −∞ is NaN and gives nil, which agrees with `unscaledViolation`.
- `Violation.reportThreshold` is read in the guard and in the text; there is no 1e-6 literal in the source.
- Paths: every `Simplex.solve` return with a point goes through `case .solved` or `postsolved` (via `solveReduced`, including the presolve-infeasible fallback). The crossed-bound and stopped-in-set-up returns have no point.
- Each record gets the warning once. In `postsolved` it is last; in `case .solved` it comes after the integer-columns warning and reaches the sink through `warn`.
- `postsolved` without `relativeRule` behaves exactly as before. The new parameter is last with a default, so the five test call sites and `InteriorPoint.swift:414` compile unchanged.
- `relaxed()` and `applying(_:)` keep `names`, so the name is the model's.
- README Hilbert table ("Answers with a warning"): orders 3-6 have t ≈ Σ H_ij·x_j < 3 at x ≈ 1, so no new warning is possible; orders 7-12 already count 12 of 12. `IllConditionedTests` line 193 (order 3, warnings empty) is unaffected for the same reason.
- `RoundingFloorWarningTests` comments and the Core test comment (2e12 in [2⁴⁰, 2⁴¹), ulp 2⁻¹²) are arithmetically right.
- The red and green counts in the row match the files: 29 + 8 red; 5/5 and 12/12 green; 207, 512 and 79 tests with only the two older suites failing.

**Not checked**
- Nothing was built or run. In particular, finding 1's presolve path for the exact model, and the Swift `ulp` of ±∞/NaN, were not run.
- Test targets outside Simplex, Core and InteriorPoint (BranchAndBound, CPSAT, Optimizer, Integration, Liveness, Conditioning) were not run. I read only the warning-comparing tests listed by grep, and not the B&B tree-warning tests' models.
- Whether any engine can return an infinite coordinate (finding 8's reachability).
- Whether `InstanceGenerator.constructedSuite(count: 10, seed: 402)` is well-scaled, as the "no warning" check assumes.

---

## Read again by the session (2026-12-08), nothing run

- Finding 1: `PresolveWorkspace.swift:554-555` reads `feasibility * (1 + rowShift[i])`, and
  `rowShift[row] += abs(product)` at line 244, as said; in doubles 10.00000105 − 10 is
  1.0499999998e-6, at most 1.1e-6 and above 1e-6. The model itself was not solved.
- Finding 8: the column loop of `roundingFloorWarning` (`Simplex.swift:679-682`) has no test of
  `x.isFinite`; `unscaledViolation` has one (`Simplex+UnscaledCheck.swift:43-45`).
- Finding 7: 1e-3 + 2⁻¹⁰ prints 0.0019765625 and 2e-3 + 2⁻¹⁰ prints 0.0029765625.
- Finding 12: `roundingFloors(at: x)[row]` after `rowTermMagnitudes(at: x)` in the same function;
  `LPNames.row` builds the whole table on first use.
- Findings 9, 10 and 11 are about sentences this session wrote in the row; each is as said.
- Findings 2 to 6: the tests are as described (every warned point is (1, 1), every named row has
  the floor of row 0, default tolerances end to end, an identity presolve in `postsolved`). No
  mutant was run.
- The reviewer's "ulp of a value that is not finite is NaN" agrees with what a probe printed
  before the step (`Double.infinity.ulp` is NaN).

Recorded as 0 fixed of 12: nothing repaired, no test added, put to the owner.
