# Review of step TRE-03.1 (model claude-opus-5-6)

Commands, all under the lock: `swift build --build-tests`, then `swift test --skip-build --filter 'ReviewTRE03Step1'`
(`review.log`: 14 tests; 8 confirmations green, 6 findings red with 7 issues). Mutant build and run: `mutant.log`.
After the mutants the source was put back, built again (exit 0), and compared equal to `V/ref`.
After that last run one doc comment of the test file was reworded; no code changed.

## 1. The row against the code

| Clause | |
|---|---|
| d on the structural columns | met; rebuilt as c − Aᵀy, `reducedCosts` not read (`R6e_reported_reduced_costs_cut_a_point`, `R6e_reported_repaired`) |
| ρ = Σ(y⁺rl − y⁻ru) plus the objective's constant | met; a multiplier on a missing side is 0 in d and in ρ (`R6e_missing_bound`, `R6_weak_duality`) |
| `usesCutoff` true | met |
| `atLeastForm(cutoff:)` = (−d, ρ − U) | met; ρ − U rounded down once more (`R6d_at_least_form`) |
| Done when: 50 LPs, 200 points, 1e-9 | met: `theCutoffRowFollowsWeakDuality` (passed in the author's green log and in my mutant run, whose mutants do not touch it) |
| `cleaned` for cutoff rows (not in the row, needed) | right end, ρ falls (`R7_cleaned_point`) |

The 19 theorem names cited in the step's lines and tests that I looked up all exist (grep, read).

## 2. Findings

### Critical: none

Step 1's code is reached only with the option on; `cleaned` on a ray row takes the path it took (read). I did not run the
fingerprint test.

### High

**H1. Healthy cutoff rows are refused wholesale on models with continuous columns without an upper bound.** RAN.
`aRowThatProvesItsNodeIsNotLostToRoundingOnAColumnWithoutABound`. `DualProofPool.swift`, `cleaned`
(`guard bound.isFinite else { return nil }`), fed by `fromCutoff`. A basic column has d_j = 0 up to the rounding of y; when that is
−1e-17 and x_j has no upper bound, the term has no least value and the whole row goes. In a cutoff row every basic
column cancels, so this is the usual case.
- 100 mixed models, node LPs a thousandth above the cutoff: **448 of 741 healthy rows refused, 39 of 100 models left with none**.
  With the bound 4 on the same columns: 0 of 748.
- The refused terms are at most 3.0e-16 of the row's largest coefficient. Without them the row is missed over the whole LP
  relaxation by at most 4.3e-11.
- Whole searches, 60 models each, `dualProofs` alone: 105 cutoff rows with the bounds, 38 without.
- Through `BranchAndBound` with its default presolve, 44 of the 60 models are searched with such a column.
- Never a wrong row, only missing ones. It is §13.17 item 79 (c) again, for the kind of row it hits hardest. The comment of
  `CompiledLP.dualBound(y:near:missing:)` describes the same effect ("would refuse nearly all of them").
- Smallest repair seen (NOT built): clean at `lp.impliedColumnBounds` where a bound is missing (rescues 294 of the 448, measured,
  and those still close their node); for the rest charge |d_j|·`dualProofCancelledReach`, about 3e-10. The first test in
  step 3 (`excludes` on the raw row) is −∞ for the same term and must change with it.

### Medium

**M1. The allowance takes a healthy row's strength where basic columns have no bound (or one of 1e6 and more).** RAN.
`theAllowanceOfUnboundedBasicColumnsLeavesAHealthyRowItsStrength`. Each is charged 4.4e-12·1e6 per unit of |c_j| + Σ|a_ij·y_i|.
2,000 columns in [0, ∞) of cost 100: ρ = 1000 falls by 1.78 and the node, 0.1 % above its cutoff, is no longer closed. The author's
"about 1e-10" is for binaries. Repair seen: where every c_j·x_j is ≥ 0 on the bounds, a point worth at most U has Σ c_j·x_j ≤ U − c0,
which bounds the objective's share by about 2·roundoff·(U − c0).

**M2. The promise of `fromCutoff` is false for a long objective.** RAN. `aLongObjectiveIsPaidForInAColumnThatDoesNotCancel`.
The comment limits "every admitted point" to values of 1e6 only in columns that cancel; `excess` is capped at 1e6 for every column.
80,001 columns, x0 = 2³⁰ with d = c = 1: an exactly feasible point, read at its own computed value, has its own box closed.
By the letter of the brief this is high. I grade it medium: weak duality bounds the harm (below). Repair: cap `excess` at a
finite bound of the column and not at 1e6, or say so in the comment.

**M3. A column that cancels and has values above 1e6.** RAN. `aColumnThatCancelsInTheCutoffRowIsPaidForWhateverItsValues`.
The documented limit of item 79 (a), in a cutoff row: z1 = z2 = 1e8, x = 0.7 is admitted, worth 0, and lost at U = 0. By the letter
high; known, open, and written in the comment.

*Why M2 and M3 are bounded (by hand, not proved in Lean).* c·x + c0 ≥ ρ + d·x − e, e being what the point misses the rows and the
objective by. A point worth less than U − e therefore satisfies the row. A lost point is within e of the cutoff (about 1e-2 at 1e9
in M2, 4e-4 at 1e8 in M3), so an answer is off by at most the gap and e. A ray row has no such bound.

**M4. False sentence.** RAN. `theShareOfALongObjectivePassesTwoRoundoffsWhereTheCommentSays`: "(n + 1)·2⁻⁵³ … with more than
2·10⁴ columns that share is above 2·roundoff". It is above from 4·10⁴; the code charges twice the share, on the safe side.

**M5. False sentences for the new kind of row.** RAN. `whatActivitySaysOfARowIsTrueOfACutoffRow`: the comments of `activity(at:)`
and `largestActivity` say when "the row" holds or has no point, and are true of a ray row only. No source line reads them wrongly
(the one caller guards). Also the field comments of `constant` ("right-hand side of the ≥") and `allowance` ("`fromRay` sets it").

### Low

**L1. Two parts of the code are held by none of the step's tests** (mutants 1 and 2 below). My confirmations hold them now.

## 3. The open choices of this step

1. `reducedCosts` not read: keep.
2. A multiplier on a missing side set to zero: keep; refusing would lose healthy rows and nothing is claimed.
3. The allowance covers the objective row: keep; it is needed. Its reach of 1e6 for unbounded columns is M1.

## 4. Sound (RAN, `ReviewTRE03Step1ConfirmationTests`)

- Against enumeration: 40 models (equations, ranged rows made here, both senses, c0, costs from 1e-3 to 1e6), 240 rows of arbitrary
  multipliers, 835 of them on a missing side: 11,520 readings at a point's own value or above, in the whole box and in random boxes:
  every point kept; 0 rows refused.
- Edge of the tolerance with a share per column, wholly cancelling ones among them: 2,946 points, 0 lost, 1,686 rows with a
  dropped term.
- ρ − U never above the exact difference (2,000 draws). The long objective is paid for up to 1e6. An equation and a range take the
  side of the sign. A free column and a problem without rows are handled. A row without a term is not kept, which loses
  nothing (it says U ≥ ρ, and ρ bounds the root LP).
- By hand: no column bound enters ρ; no U is stored, so a later cutoff only strengthens the row; the relaxation is taken of ρ once.

## 5. Mutants

Source, one build, `DualProofCutoffTests` and my confirmations:

| Mutant | The step's tests | Mine |
|---|---|---|
| 1. `atLeastForm` without `.nextDown` | **survives** (3 − 10 is exact) | red |
| 2. `excess` = 0 | **survives** (six columns at most) | red |
| 3. no `isFinite` guard on y | red: `aMultiplierOnASideItsRowHasNotIsLeftOut` | red |
| 4. |c_j| left out of the size | red: `theAllowanceCoversTheObjectiveRow` only; the 3,000 edge problems do not see it | green |

By reading only, not run: c0 left out of ρ → `theCutoffRowFollowsWeakDuality`; the reported d read → `theReportedReducedCostsAreNotRead`;
a missing side refused → `aMultiplierOnASideItsRowHasNotIsLeftOut`; the wrong end in `cleaned` → `aCutoffRowIsCleanedAtTheEndThatKeepsItValid`;
no allowance → `aPointAtTheEdgeOfARowIsKeptAtItsOwnValue`, which holds that premise itself.

## 6. Not checked

The fingerprint test with the option off; a release build; MIPLIB; the time `fromCutoff` takes; rows with cuts in `lp` (read only); the
interior point; H1 on real instances; the repairs named above (only the rescue count of H1 was measured).

The copy of the test file in TREE differs from the one here by that one reworded comment line: the lock was held by step 4 for
more than 18 minutes when I wanted to put it in, and I did not wait for it. Take the copy here.
