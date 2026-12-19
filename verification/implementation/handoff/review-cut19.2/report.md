# Review of step CUT-19.2 (`IntegerEnumeration.worstCutViolation`)

The row's review: one Opus 5.5 · high agent, read-only, on frozen copies of `refs/steps/CUT-19.2`
(`brief.md` and `step.diff` beside this file). 2026-12-18; 119,381 tokens, 20 tool calls,
3.4 minutes. The agent returned its report as its final message; the session saved it here,
unchanged below. The session's grading of each finding, and what was done, follows it.

## The reviewer's report

Review of CUT-19.2 (`IntegerEnumeration.worstCutViolation`, after/Sources/ZTronLPTestSupport/Enumeration.swift lines 309-393; section CUT-19.2 of after/Tests/ZTronLPBranchAndBoundTests/MIRCutTests.swift). I did not build or run any Swift. Everything below comes from reading the code plus python3 -I arithmetic. I wrote nothing to the project and no scratch files.

FINDINGS (most severe first)

1. MEDIUM: the doc's claim about the direction of the error is false. The oracle can report a smaller violation than the exact one, and so call an invalid cut valid.
   Where: Enumeration.swift, the doc sentence "a point that the solver admits a little outside a row or a bound gives a violation a little above the exact one", and the `.optimal` branch, which takes the minimum as a·x at the returned point.
   Why: the simplex accepts `.optimal` when reduced costs are within `tol.dualFeasibility` = 1e-7 (Strategy.swift:12). Examples: `restoreDualFeasibilityByFlipping` only flips when d_j < -1e-7 (SimplexEngine+Dual.swift:106), and the unscaled check allows 1e-7·max(1, terms) (Simplex+UnscaledCheck.swift:80). So the returned point can be suboptimal for "minimize a·x" by up to about Σ|d_j|·(xu_j - xl_j). The activity is then above the true minimum, and the violation is below the exact one. The scaler does not scale the objective beyond the column factor (Scaling.swift:160), so nothing rescues a small d.
   Concrete input (by reading, not run): x integer in [0,0], t continuous in [0, 1e6], row x + t ≤ 2e6, cut -1e-8·t ≥ -0.005.
   - Exact worst violation: -0.005 + 1e-8·1e6 ≈ +0.005, so the cut is invalid. Checked with Fraction: 0.00500000000000000010.
   - Expected path: t starts at its lower bound with d_t = -1e-8 > -1e-7, so it is not flipped. The slack basis is primal feasible, so the run ends `.optimal` at t = 0. The activity is 0 and the oracle returns -0.005, i.e. "valid".
   Two further cases point both ways:
   - Upward: an assignment that is infeasible by a hair but accepted as feasible adds a violation.
   - Downward: an assignment that is exactly feasible but answered "infeasible" loses its violation entirely.
   So the sentence is wrong in general. For CUT-21.6 (threshold 1e-7, continuous ranges of a few units), a reduced cost inside the tolerance band can hide a violation several times the threshold.
   Fix options: correct the doc, or make the number safe. `CompiledLP.dualBound(y:)` (DualBound.swift) gives a rigorous lower bound on the minimum from `analysis.dual`. `lower - dualBound` is a safe upper bound on the violation, available whenever `dual` is.

2. MEDIUM (design; this is the CUT-19.2 side of the known nil item): "no assignment is feasible" returns nil, but O1 says the cut is valid there.
   Where: the `return worst` at the end, and the doc line "The cut is valid for the model exactly when that is not positive".
   Why: `O1_valid_iff` with no feasible assignment makes the right-hand side hold vacuously, so the cut is valid. The natural answer is the maximum over an empty set, -∞. The same holds for `box.size == 0`, an integer column with no integer in its bounds.
   How a §6.10 caller is misled: CUT-21.6 and CUT-22.3 are written as "worstCutViolation of every cut is at most 1e-7".
   - Written as `(worst ?? 0) <= 1e-7` or `if let`: every refusal passes silently. That covers an LP that stopped or failed numerically, the limit being exceeded, and a bound that cannot be listed. An invalid cut is accepted (critical outcome, via refusal).
   - Written as `worst != nil && worst! <= 1e-7`: a generated model whose every assignment is infeasible fails, even though every cut on it is valid (a healthy case refused).
   Recommendation: return -∞ for "no feasible assignment" (including size 0), and keep nil for refusals only. The test `theWorstViolationWithoutANumber` (the `empty` model) currently pins nil and would change with it.

3. MEDIUM: test gap in `worstCutViolation`'s own refusal branch.
   Mutant that survives: `default: return nil` changed to `default: break`, so a stopped or failed LP counts as infeasible. No test hands the function a status other than optimal, infeasible or unbounded; every test uses the real simplex on easy LPs. This is the branch that stops a stopped LP from hiding a violation, so it should be tested with a stub closure returning e.g. `.noSolution(stoppedBy:)` or `.numericalFailure`, expecting nil.

4. LOW: other mutants that survive, all with no test exercising them:
   - (a) Dropping `point.count == lp.n` from the `.optimal` guard, or replacing that guard's `return nil` with skipping the assignment. No stub returns `.optimal` with no point or a short one.
   - (b) Deleting `guard !violation.isNaN else { return nil }`. A NaN met first would be returned as the answer, because `v > NaN` is always false. A NaN met later would be ignored.
   - (c) Deleting `guard a.allSatisfy(\.isFinite)`. No test has repeated coefficients whose sum overflows, e.g. columns [0,0], coefficients [1e308, 1e308] → a = inf.
   - (d) Replacing `try await solve(...)` with `guard let analysis = try? await solve(...) else { return nil }`. This still compiles under `rethrows`, and no rethrow test exists for this function, unlike `theMixedOptimumRethrows`.
   - (e) Changing `case .unbounded: return .infinity` to `worst = .infinity` and continuing. It survives because both assignments of the `open` model are unbounded and no later refusal follows.
   - Mutants that do not survive: the coefficient half of the first guard is redundant with the `a` guard (an equivalent mutant), and dropping `lower.isFinite` is caught by the -∞ case.

5. LOW: the answer depends on the order of the assignments, which the doc does not state.
   If the assignment listed first is refused (stopped) and a later one is unbounded, the answer is nil. In the reverse order it is +∞. A +∞ is a sound claim (a feasible assignment with no minimum makes the cut invalid), so it could win over refusals. At least the doc should say the first early exit met decides.

6. LOW: doc sentences that say more than the code or the proofs support.
   - (a) "one without is the +∞ below, O2_needs_attains": O2 only shows that O1's right-to-left direction fails without Attains. It does not prove that an unbounded assignment makes the cut invalid. That is true for an LP (feasible and with no minimum means unbounded below), but it is not what O2 states.
   - (b) The Returns list of nil causes is incomplete. It says "an integer column is unbounded" but omits a NaN bound or one beyond 2^53, which `mixedOptimum`'s doc does list. It also omits a summed coefficient that overflows, `.optimal` without a point of lp.n values, and a NaN violation.
   - (c) "summed here in the order of the columns" means column index 0..<n, skipping zeros, not the order of the `columns` parameter. This is ambiguous.

CHECKED AND FOUND SOUND

- Sign:
  - Minimization model: `withObjective(a)` stores c = a.
  - Maximization model: it is given -a, and `withObjective` negates again with `$0 == 0 ? 0 : -$0`, so the stored c = a exactly. The internal problem minimizes a·x in both senses.
  - -0.0: `a` starts at +0.0, and 0.0 + (-0.0) = +0.0, so `a` never holds -0.0. The -0.0 entries that `a.map { -$0 }` makes are mapped to +0 by `withObjective`. The `a[j] != 0` filter skips either. The constant is 0 and not read.
- Unbounded: the simplex returns `.unbounded` only on a primal-feasible outcome whose ray passes `unboundedIsVerified` (SimplexEngine+Driver.swift:504, 1473). With bound perturbation it does so only after a clean-up on the true bounds (Driver.swift:597). So +∞ rests on a feasible assignment, which is right. With presolve off the simplex does not produce `.infeasibleOrUnbounded`. An IPM closure would give that status, and the function then returns nil, which the "anything else" doc covers. nil for a non-finite coefficient or `atLeast` is defensible: there is no number to compare.
- Claim 5: `mixedOptimum` is unchanged. A diff of `before` against lines 1-307 of `after` differs only in the closing brace.
- Test arithmetic, redone with Fraction and doubles:
  - -2.4 - (-2.5) = 0.10000000000000009 in doubles, within 1e-9; exactly 1/10 in rationals.
  - -x ≥ -2 gives -2, -1, 0; -x ≥ -5 gives -3.
  - 3x - 2t ≥ 1 gives 3, 0, -4, with x = 3 infeasible.
  - The `open` and `bound` models are right (min -t = -5 on both assignments).
- The tests catch these mutants:
  - Dropping the maximization flip: the maximize model then gives -0.4 instead of 0.1 in `aValidCutHasNoViolation`, and `eachAssignment...` fails.
  - `.unbounded` returning nil, or treated as infeasible: the result is nil instead of .infinity.
  - Largest replaced by last: the last gives -4 instead of 3 in `eachAssignmentMinimizesTheActivityOfTheCut`.
  - Largest replaced by smallest.
  - Repeated columns overwritten instead of summed: -0.9 instead of 0.1.
  - Dropping `.relaxed()`: the `hasIntegerColumns` expectation fails.
- Preconditions match the doc. The odometer and the box come from 19.1, unchanged.

NOT CHECKED

- I did not run the simplex on finding 1's example. Whether the run really stops at t = 0 depends on its start statuses and on the automatic cost perturbation and clean-up. It is argued from the tolerance checks I read.
- Whether `InstanceGenerator.randomMILP` with seeds 0x190250 to 0x190255 is feasible: `onPureIntegerModelsTheWorstViolationIsTheListedOne` expects it to be. I took the author's green run on trust.
- Whether the frozen copies match the checkout's `MIRCutTests+ReviewGaps.swift`.
- Release-build behaviour.
- The Lean theorems other than O1 and O2.

## The session's grading, and what was done (2026-12-18)

Nothing critical or high, by the reviewer and by me; no fix cycle, and no code line changed.

| # | Reviewer | Session | State | What |
|---|---|---|---|---|
| 1 | medium | medium | **open** (the sentence corrected) | Measured, see below: the reviewer's own example is answered exactly, the claim holds on other LPs. Failing test `MIRCutReviewFindingTests.theWorstViolationIsNotBelowTheExactOne`. |
| 2 | medium | medium | **open** | A model without a feasible assignment answers `nil`, as a refusal does. The row has "or `nil`" for it, so the other answer (the reviewer: −∞, with `nil` for refusals alone) is the owner's choice; I would take it. Failing test `theWorstViolationTellsAModelWithoutAPointFromARefusal`. |
| 3 | medium | low, a gap | settled | `aSolveWithoutAnAnswerGivesNoWorstViolation`, with a stub in place of the solver. |
| 4 | low | low, gaps | settled | (a), (b) `anOptimalAnswerWithoutAUsablePointGivesNoWorstViolation`; (c) `coefficientsThatSumToInfinityGiveNoWorstViolation`; (d) `theWorstViolationRethrows`; (e) `theFirstAssignmentThatEndsTheListDecides`. |
| 5 | low | low, a sentence | settled | The doc now says that the first assignment that ends the list decides; pinned by `theFirstAssignmentThatEndsTheListDecides`. That `+∞` should win over a refusal wherever it comes is a change of behaviour, not made. |
| 6 | low | low, sentences | settled | (a), (b), (c) corrected in the doc comment of `worstCutViolation`. |

Recorded in the journal as 6 findings, 4 fixed.

**Finding 1, measured** (`probe-finding1.txt`; the probe was a throwaway test in a scratch copy).
- The reviewer's example (`−1e-8·t ≥ −0.005`, t in [0, 1e6]) and five variants down to a range of
  4: the simplex puts t at its upper bound in every one, and the oracle's number is the exact one.
  The path the reviewer expected ("not flipped, ends at t = 0") is not the one the engine takes.
- The claim itself holds. 3,000 random LPs (3 to 5 columns, 2 or 3 rows) were solved with an
  objective a and with 1e6·a, and the activity a·x of the two points compared. With coefficients
  of 1e-9 to 1e-7 and ranges of 4 to 1e5: the tiny objective stops above the minimum on 84 of
  3,000, by up to 2.95e-5. With coefficients of size 1 and ranges of 1 to 4, the scale of this
  group's test models: 0 of 3,000.
- Case 16 of the first family is the failing test. In exact rational arithmetic (all 210 choices
  of four active constraints): the minimum is 4.7878232198e-05, at the vertex of row 0 with three
  bounds; the simplex's point has the activity 7.7395972224e-05 and is feasible. The cut
  `a·x ≥ 6e-05` is violated by 1.21e-05 and the oracle answers −1.74e-05.
- What could be done, not built: scale the cut by a power of two before the solve (it answers
  the family above, where every coefficient is tiny; it does not answer one tiny coefficient
  among large ones); take `lower − dualBound` from the solver's multipliers (`CompiledLP.dualBound(y:)`, the
  reviewer's proposal: always on the safe side, and `+∞` where a column without a bound keeps a
  reduced cost);
  or hand the oracle a simplex with a tighter tolerance on reduced costs.

**The gaps, measured.** `redgreen-cut19/cut19.2-mutants.txt` (table `cut19.2-mutants.json`): 7
changes to `worstCutViolation`. With each one the 15 older tests pass and a new test fails.

**After the review.** `redgreen-cut19/cut19.2-after-review.log`: `MIRCutTests` 20 of 20;
`MIRCutReviewFindingTests` 4 tests failing on purpose, 4 issues.
