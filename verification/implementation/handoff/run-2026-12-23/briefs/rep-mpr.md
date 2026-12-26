# Brief: repairs in the doubleton-equation rule, group MPR-03 (the tolerances do not know the ratio q)

Read `/private/tmp/claude-501/s/149215044765/scratchpad/briefs/RULES-repair.md` first: it is
part of this brief.

- PKG = `/private/tmp/claude-501/s/642156962994/scratchpad/pre/pkg` (warm debug build),
  S = `/private/tmp/claude-501/s/149215044765/scratchpad/rep-mpr`.
- Read: `R/SPECIFICATION-v0.2.md` §13.17 item 76 (all of it) and item 78 (a); the six
  reports `R/verification/implementation/handoff/review-mpr-03/step<k>-report.md` (6, 4, 5,
  3 first) and `review-mpr-04/step4-report.md` (the chain as a linear program);
  `R/verification/lean/DoubletonEquations.lean` (the substitution x_j = p − q·x_k; **"a ratio
  integral only within a tolerance misses the row by up to |a_j|(|q − q^|·M + |p − p^|),
  attained"**; where the claims stop) and `DoubletonDuals.lean`; design §7.8 and the rows
  under "##### MPR-03"; NOTES.md on the presolve workspace and its overlay.
- Test files to bring in (target `ZTronLPCoreTests` unless their imports say otherwise): the
  six `review-mpr-03/tests/ReviewMPR03Step<k>Tests.swift` and the files of
  `review-mpr-04/tests/`. Already in PKG: `DoubletonFindingTests.swift`. Expected red
  before you: MPR-03 step 1: 3, 2: 3, 3: 5, 4: 7, 5: 7, 6: 6; MPR-04 step 1: 4, 2: 4, 3: 5,
  4: 6.
- Whole targets before and after: `--filter ZTronLPCoreTests` (about 90 names fail on
  purpose), `--filter ZTronLPSimplexTests`, and of `ZTronLPBranchAndBoundTests` the suites
  that run `presolve: .reduce` (grep them; the whole target once at the end).
- Your files: `Sources/ZTronLPCore/Model/PresolveRules+Doubleton.swift`,
  `PresolveWorkspace.swift`, `Presolve.swift`, the target's `Constants.swift`. New finding
  tests go into `Tests/ZTronLPCoreTests/DoubletonRepairFindingTests.swift`.
- The rule is `.doubletonEquations` in `Rules.milp` (run by `presolve: .reduce` only) and,
  when named, in mode `.full`; it is NOT in `Rules.all` (the default LP presolve): do not
  add it there. With the rule not in the set nothing may change by one bit.

## The findings (items 76 (a), (b), (c)); kits `REP-76a`, `REP-76b`, `REP-76c`

What is judged in the kept column's units is paid by the removed column |q| times over.
The repair the reviews saw, not built: judge the snap and the crossing by the REMOVED
column's miss, |q| times the distance, plus the row's rounding. Do the error analysis
first, in exact arithmetic with the Lean file's bound, for a chain as well as for one
equation (along a chain the ratios multiply); then the code.
- **(a) critical, in a whole search with `presolve: .reduce`.** A chain of 20 rows
  `x_t − 10·x_{t+1} = −1`, x in [0, 100]: `.optimal` 24.21 where the optimum is −53 (and as
  a linear program with the rule named in mode `.full`: +24.0 for −53.19). Nothing limits
  the ACCUMULATED ratio. Tests `aChainOfDoubletonsKeepsTheOptimum` (MPR-03 step 6),
  `aChainOfEquationsKeepsTheOptimumOfALinearProgram` (MPR-04 step 4). A healthy chain must
  still be reduced as far as the error allows: weaken by the measured error (stop
  substituting into a column when the accumulated factor times the working tolerance
  would exceed what the removed column may miss), do not switch the rule off for chains.
- **(b) critical at the level of the rule's functions.** The integer snap too loose at
  large |q| (`x + 2000000·y = 1999999999` admits y = 1000, so x = −1) and too tight at
  small |q| (1,048 of 4,000 cent amounts lose their point, 970 of which M1's snap keeps);
  a crossing within the tolerance becomes the midpoint and the removed column comes back
  outside its box (−0.025 to −0.04 for [0, 1] at q = 1e6); the row's recorded rounding
  `rlRounding` is not read (a model with an exact point called infeasible); the shift
  `a_rj·p` of another row's bound has no limit (a bound of 10 moves by 7.6e-7 at b = 1e10).
- **(c) high.** Of two continuous columns the one with the TINY entry can be the one
  removed (`1e-7·x0 + x1 = 1`: q = 1e7). **Decided for the absent owner:** the row's wording
  loses to the error analysis: between two columns of the same kind remove the one that
  makes |q| smaller, unless the integrality roles forbid it; say what HiGHS does if its
  source is on this machine (`find / -name 'HPresolve.cpp' 2>/dev/null`; do not download)
  and what the choice costs in reductions on the reviews' families. A right-hand side of
  1e9 or more brings the removed column back outside its bounds (23 of 88 models). The snap
  ends a search in `.numericalFailure` (`x + 1e8·y = 4e8 + 0.25`). **Healthy cases
  refused:** the second integrality test refuses 377 of 1,000 pairs in tenths (the weaker
  test the reviewer measured: half a unit in the last place of each number, 0 of 2,000
  wrong controls); the 1e8 limit refuses q = ±1 in a row that already spans 1e8 (100 of
  100 models with a big M of 1e9).
After (a) to (c): the sound part must stay sound (item 76 (e): 800 small mixed models,
`.reduce` against `.boundsOnly` and enumeration; rerun the reviewer's test of it).

Then, if you are well inside your means, **item 78 (b)** (medium, to repair before the
rule may enter the default LP presolve; kit `REP-78b`): `reduceBasis` is not inverted for
a transferred end (1 or 2 basic columns too many on 210 of 210); a wrong-signed d'_k
within the tolerance comes back 1/|q| times as large; the kept column's reduced cost 9.4e-9
at q = 1e3 where the row promises 1e-9 (two one-line repairs tried as mutants by the
reviewers: read `review-mpr-04/step2-report.md` and `step3-report.md`). And the older test
`activitiesStayCurrentThroughThePasses` (`Tests/ZTronLPCoreTests/PresolveActivityTests.swift`)
whose own reference is wrong (`review-mpr-04/step4-report.md`: it reads the columns as
given, not the working matrix): write the corrected twin beside it and say so. Leave red
and say so: item 76 (d), item 78 (c) (the quadratic reverse walk), the sentences.
