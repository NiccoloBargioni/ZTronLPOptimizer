# Review of step TRE-02.6 (claude-opus-5-6), 2026-12-22

Tree: `step6/tree`, step 6 as built, debug. Tests: `ReviewTRE02Step6Tests.swift`, output `review.log`
(12 test functions, 3 red with 5 issues, 9 green, 51.7 s). Probe output: `probe1.log`, `probe2.log`, `probe3.log`.

## Findings

No critical and no high finding.

**Medium 1. A ray that passed the check loses its row to a rounding error on a column without a bound.** RAN.
`TreeSearch.swift` `keepProof` (the `cleaned` call), the rule itself in `DualProofPool.swift` `cleaned`, step 1.
Test `aRayThatPassedTheCheckIsNotLostToARoundingErrorOnAColumnWithoutABound`.
150 small mixed models (6 integer columns, 5 continuous ones in [0, inf)): 163 of 491 rays that passed the check
left no row (33%); on 3 of the 41 models with a ray no row was kept at all. The primal method: 188 of 587.
The terms responsible are at most 6.0e-16 of the row's largest coefficient; `farkasCheck` skips such a column
(`farkasNegligible`), `cleaned` refuses the row. With those terms left out, all 163 rows hold over the LP
relaxation (worst miss 4.9e-15 of the largest coefficient). The same family with an upper bound of 4: 0 of 452 lost.
Row TRE-02.3 asks for exactly this refusal, so step 3 is as specified; step 6 is where it costs. On the nine
MIPLIB 3 files I ran no column was without a bound after the presolve, so it did not occur there.
*Smallest repair:* in `cleaned`, a term at rounding size on a missing bound is dropped against a finite reach (as
the package's checked dual bound does for a column without a bound) and the constant falls by |a|*reach. It needs
a decision: in exact arithmetic the row then holds only for points within the reach.

**Medium 2. The comment of `keepProof` rests on three theorems that do not exist.** Read, and a test on the text.
`R3_with_cuts`, `R4d_cutoff_bounds_fail`, `R4h_cleaned_may_not_close` are not in `DualProofs.lean` as handed to me.
Test `theCommentOfKeepProofNamesTheoremsThatExist` (3 issues). The facts stated are right; the names are
`R3_valid`/`R3b_with_cuts`, `R4e_cutoff_bound_breaks_enumeration`, `R4g_cleaned_row_may_not_close`; the file's R4d
(`R4d_missing_bound`) says something else. The same three names are in `DualProofPool.swift` (steps 2 and 3) and
still in kit 8; there `R4_clean` and `R4f_relax` do not exist either (`R4a_drop`, `R4b_relaxation`), and `R4b` is
cited for the missing bound, which is `R4d`. `R4f_relax` is in `Constants.swift` too.
*Repair:* the names.

**Low 3. A refused row leaves no trace.** RAN. `keepProof`, the last `guard ... else { return }`.
Test `aRowThatIsRefusedLeavesATraceInTheSummary`. A wrong length and a failed check are counted
(`proofRaysRejected`); a `nil` ray, a `nil` from `fromRay` or `cleaned` and a duplicate are counted nowhere (the
author says so, 6b). It hides how often the feature does nothing: on `enigma` (42, 13, 16, 25 rays in four runs of
300 nodes) and `mod008` (9, 9, 23, 23) EVERY row is refused for its support, above max(50, n/5), and the summary
reads 0 and 0. On `misc03` 8 of 12 and 31 of 44. The support rule is the specification's, not a fault of this step.
*Repair:* one more counter.

**Test gap (closed by my confirmations, no red test).** The group's 17 tests at this step stay green with each of
five source mutants, below. The one that matters: cleaning at the tree's global bounds or at the node's bounds,
the author's own choice 3e, on which the validity of the rows rests, is tested by nothing in the kit.
I found no test of it by searching kit 8 either (`keepProof` is named in no test there).

## Mutants

One build, switched by an environment variable; the unmutated run of the same build as control.

| Mutant | Group's 17 tests | Mine |
|---|---|---|
| M1 cleaned at the node's bounds | green | `aRowIsCleanedAtTheProblemsBounds` |
| M2 cleaned at the tree's global bounds | green | `aRowIsCleanedAtTheProblemsBounds` |
| M3 checked under `node.changes`, not the LP's bounds | green | `theRayIsCheckedUnderTheBoundsOfItsLP` |
| M4 `proofsAdded` counts refused duplicates too | green | `whatIsCountedAndWhatIsKept` |
| M6 a ray that fails is counted and kept all the same | green | `whatIsCountedAndWhatIsKept` |

(There is no M5. In those runs my mixed-model test was also red, control included: it compared two different
engines. That was a fault of my test; it is corrected and green in `review.log`. The mutants were not run again.)

## Found sound

- **The LP that was solved** (read + RAN). `BranchAndBound` gives `TreeSearch.lp` and every worker the same
  `searchLP`; `applying` changes column bounds only. 200 pure-integer models, all four cut families, the real
  `BranchAndBound` with an engine that records its LPs and rays; `keepProof` then run on those (the pool itself
  cannot be read through `BranchAndBound.solve`). 170 models searched with cut rows:

  | Search | rays | on cut rows | added | rejected |
  |---|---|---|---|---|
  | dual, cuts | 68 | 46 | 38 | 0 |
  | primal, cuts | 81 | 60 | 46 | 0 |
  | dual, no cuts | 455 | - | 244 | 0 |
  | dual, no cuts, `nodePropagation` too | 12 | - | 8 | 0 |
  | dual, cuts, `nodePropagation` too (probe) | 0 | - | 0 | 0 |
  | primal, cuts, `nodePropagation` too (probe) | 2 | 2 | 2 | 0 |

  Every row holds at every enumerated feasible point; every status and optimum is the enumeration's.
  A ray without its entries for the cut rows is rejected and counted.
- **The bounds it cleans at** (read). `TreeSearch.lp` is a `let`; root propagation, `rootFixings` and incumbents
  write the tree's `globalLower/Upper`, never `lp`. The presolve's bounds are there before the search: rows are
  valid for the presolved problem's points, not for each point of the problem as given (rule P4), as the search is.
- **Bounds tightened for one LP** enter the check only; no ray was rejected for them.
- **After the `await`** nothing of the worker is read: the ray is a copy, the return value uses `result` only.
  30 models twice: same rows, order, bits, ids. Three workers on one tree, 30 models: optimum right, rows valid.
- **Mixed models**: 300 models, with and without cuts, on against off: status, objective, bound, nodes, LP
  iterations identical, 0 of 600 pairs differ. 178 rows hold over the LP relaxation. With cuts (probe): 62 rows
  hold at the minimum of the row over the mixed-integer model.
- **A search cannot lose its optimum by the known tolerance finding at this step**: no node reads the pool. On
  these models no kept row was missed by the optimum found (closest: 1.2e-9 inside), so I have no number for a loss.
- **Cost, debug build**: `keepProof` 0.7% of the search time on the 200 models without cuts (455 rays), at most
  4% on MIPLIB 3 (`flugpl`), mostly below 1%. Option off: the engine is never asked (RAN, 40 searches).
- **Rejections are rare**: 1 ray in all my probes, on a model with rows scaled by 1e-5 to 1e5.
- **The six corrected expectations**: `ended` accepts `.gapReached`; the objective is still compared with the
  enumeration to 1e-9, and `.gapReached` is a proof. Not weaker than the row.

## Not a finding of this step

- Mixed models 16 (both families) end `.numericalFailure` with cuts and my recording engine, with `dualProofs`
  off as well. Some mixed models with cuts and the default engine do too (14 and 11 of 150), on and off alike.
- `NodePropagationTests.theFlagsWithoutCodeBehindThemChangeNothing` says `dualProofs` has no code behind it: false
  at this step, corrected in kit 8.

## Names

All names used exist in kit TRE-02.8 (searched, not compiled there).

## Sources

The two mutated files restored; the five files of `BranchAndBound` and `Propagation.swift` compared equal to
`step6/scratch` with `cmp` before the final run.

## Not checked

A release build; cost on large models; `InteriorPoint` as node engine (no ray by design); `presolve: .reduce`;
the pool inside a real multi-threaded `BranchAndBound` run; my file against kits 7 and 8; the numerical repair of
Medium 1.
