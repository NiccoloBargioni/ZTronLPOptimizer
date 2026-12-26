# Brief: no "infeasible" from a certificate that leans on a bound the column does not have (the LP engines; model 399, high behind an option; 29 models of the default solve, critical by the letter)

Read `/private/tmp/claude-501/s/149215044765/scratchpad/briefs/RULES-repair.md` first: it is
part of this brief, its last section "Proof against regression" included. Where it
describes PKG, read instead: PKG is the repository's state at the minute you were started
(`S/base` = PKG then).

- PKG, S, the lock name and the clock time to hand back by are in the message that started
  you.
- **Time (the owner's word: a pass must not run for hours): hand back by that clock time
  with whatever is finished.** Read the clock with `date -u`. Hand back the pieces that
  are finished and proven; an unfinished piece is taken out of the kit and described. At
  most 5 builds, and one more for the proof run of the rules.
- **Every `swift` and every `swiftc` command goes between
  `zsh /private/tmp/claude-501/s/149215044765/scratchpad/tools/build_lock.sh take <name>`
  and `… release <name>`** (take waits up to 9 minutes and prints `WAIT`: call it again;
  Bash timeout 600000; release at once; nothing of yours compiles or tests after the
  release; debug builds only; a whole test target only where this brief names it). The
  pass before you compiled its probes with a standalone `swiftc` outside the lock: that
  is not allowed, the lock is what keeps the machine at two builds. HiGHS
  (`/opt/homebrew/bin/highs`, 1.16.1) only after `cd` into `S/authors/scratch`. No
  sub-agents. No downloads; never call `lean`, `lake` or `elan` (the session compiles a
  Lean file you write into `S/lean`; no Mathlib).

## What the owner has said that binds this repair

- "High findings must be fixed" and "And proven to prevent regression" (2026-12-24).
- A safety fix must not refuse a healthy case; weaken by the measured error
  (2026-12-03). Here that is the whole difficulty: the pass before you measured that a
  stricter skip inside `CompiledLP.farkasCheck` (1e-12 of the column's own terms) makes
  model 399 right and turns 41 other models into failures, 25 of them rightly
  infeasible. **A model that ends "infeasible" today and has no point ends "infeasible"
  after your change, and no solve that ends today ends in a failure.**
- HiGHS is the reference for a numerical pick (2026-12-14). On the 29 models of the
  default solve HiGHS 1.16.1 with presolve says "Infeasible" on 28 and "Unbounded" on
  the other (474); without presolve it has an optimum on 660 at a point that misses a
  row by 0.08 of what the checker allows. On model 399 its simplex has the optimum
  (5566671.762) and its interior point says "Infeasible". So the session grades the 29
  as medium (the same pick as the reference) and 399 as high (the reference has it): a
  decision taken without the owner. **Repair 399 and whatever of the 29 the same repair
  reaches; do not chase the rest of the 29 at a cost to models that are right today.**

## The findings

Tests, bare and red today (do not edit them):

- `ZTronLPBranchAndBoundTests` `WithinTheCheckFamiliesFindingTests/thePrimalSimplexFindsTheOptimumOfModel399`
  (`Tests/ZTronLPBranchAndBoundTests/WithinTheCheckFamiliesFindingTests.swift`): the primal
  simplex calls model 399 of the nearly parallel rows infeasible; its optimum is
  5566671.762133344 at x0 = 5561110.65 (exact arithmetic on the numbers as stored).
- `ZTronLPSimplexTests` `InfeasibleWithAPointFindingTests/aModelWithAPointIsNotCalledInfeasible`
  (three models: 660, 1205, 1368 of the same family, whose points have no entry beyond
  30,005 and miss nothing by more than 4e-7 of the checker's allowance): the default
  `Simplex()` calls them infeasible.

What the pass before you found (its report, second pass, "Item 3":
`/private/tmp/claude-501/s/149215044765/scratchpad/rep-limit/authors/report.md`; logs
beside it in `../logs/`: `infeas-judged.txt` (30 lines "WRONG": the 29 of the default
solve and 399 of the primal method, each with the exact optimum and the largest entry of
its point), `witness-29.txt`, `highs-29.txt`, `core-lp-1e-12.txt` and `core-lp-1e-14.txt`
(every LP solve of its families with the stricter skip); scripts in `../authors/scratch/`:
`exactlp.py`, `judge.py`, `highs.py`):

- `CompiledLP.farkasCheck` (`Sources/ZTronLPCore/Model/FarkasCertificate.swift`) skips the
  multiplier of a column that leans on a bound the column does not have where it is
  within `farkasNegligible` (1e-9) of the largest multiplier times the column's largest
  entry, however large it is beside its own terms. On model 399 the skipped multiplier
  is 4.92e-12, which is 4.5e-11 of its own terms and hundreds of thousands of times
  their rounding. What such a ray proves is written in the function's own comment: every
  point has Σ |z_j|·|x_j| ≥ value − noise over the skipped columns. On 399 that is
  x0 ≥ 5561109.36, and x0 has no upper bound: no contradiction, and the model has a
  point there.
- The driver (`Sources/ZTronLPSimplex/SimplexEngine+Driver.swift`, about line 580:
  `certifyInfeasibility()`, `secondOpinion(after:…)`, `sidesThatUndoTheClaim()`,
  `decideOnMovedSides`) takes `farkasCheck(...).certifies` as the proof of the claim
  "infeasible", and asks the other method only where it fails.

## The way to try first (measure before you build; say what you measured and rejected)

1. **A strict reading that decides only whether the other method is asked.** Since the
   kit of the second pass (in PKG if the session has applied it: check that
   `Simplex.provesWithNothingLeftOut(_:thatNoPointHolds:)` and
   `Simplex.withTheBoundsThatRowsShow(_:)` exist in
   `Sources/ZTronLPSimplex/Simplex+UnscaledCheck.swift`; if they do not, say so in your
   first line and stop) there is a reading of a certificate with nothing left out, and
   bounds that the rows show for a column that has none. A ray that proves the claim
   with nothing left out on the problem with those bounds is a proof (`certificate_proves`
   in `verification/lean/SideRounding.lean`, `A1_bound_from_row` in
   `verification/lean/PresolveAudit.lean`). A ray that certifies only by the skip is the
   weaker statement above. Where the claim stands on the skip alone, the driver asks the
   other method once (what it does today for a ray that does not certify at all), and
   takes an optimum or an unbounded ray from it as the answer; where the other method
   says "infeasible" too, the claim stands as it does today. No solve that ends today
   then ends in a failure, by construction: verify that by measurement.
2. Measure on the families of the pass before you (its runner and its lists: 32,790 LP
   solves; the 1,500 nearly parallel models in the four settings; the planted healthy
   models) how many claims stand on the skip alone, how many of them the other method
   turns into an optimum, on how many of those the optimum is right (exact arithmetic,
   `exactlp.py`: never the package's own answer), and what the second solves cost in
   time and iterations.
3. Only if 1 leaves 399 or the three models of the finding red: what the phase that
   concluded "infeasible" would need to see the far point (a reduced cost of 4.9e-12
   times a reach of 5.5e6 is 2.7e-5 of infeasibility: an entering column is refused for
   its reduced cost alone). Describe it; build it only if it is small and you can prove
   that no healthy model moves.

Do not change `CompiledLP.farkasCheck` or `farkasNegligible`: the search, the presolve
and the certified postsolve read them, and the stricter skip was measured to cost 41
models.

## What must not move

- Before and after, each in its own hold, names listed with
  `zsh /private/tmp/claude-501/s/149215044765/scratchpad/tools/names.sh <log>`: the WHOLE
  simplex target (`swift test --skip-build --filter 'ZTronLPSimplexTests\.'`) and the whole
  interior-point target (`--filter 'ZTronLPInteriorPointTests\.'`). In the simplex target
  `WithinTheCheckTests/theWidePlantedModelsKeepTheirOptima` and
  `CarriedMissTests/whatHoldsByTheCheckersRuleIsAnOptimalPair` pin how many of 1,995
  planted healthy models end "optimal": both green before, both green after.
- Of the search target: `--filter 'WithinTheCheckFamilies|HandedOnEnds|ReviewPRE14Group|PresolveGrowth|ReviewDEF04Group|NodeBound|SearchEnds'`
  before and after.
- Every verdict of the 32,790 LP solves: a status that changes is listed with the exact
  answer beside it. "Infeasible" may become "optimal" or "unbounded" only where exact
  arithmetic says so; nothing becomes a failure; no "optimal" changes.
- The corpus: `--filter 'NetlibCorpusTests'` of `ZTronLPIntegrationTests` before and after.
- Time: the count of solves that ask the other method, before and after, on the same
  families, and the total iterations.

## The proof the session will ask for (rules, last section)

The two finding tests red on `S/base` and green on your kit (or, for the three models of
the second, as many of the three as your repair reaches: say which, and the test stays
red for the rest; then add a green test of your own for those it reaches); the fix taken
out and red again; the lists above name by name; a seeded test that stays: on the 1,500
nearly parallel models no model with a point (the list in `infeas-judged.txt`) that your
repair reaches is called infeasible, and every model without an accepted point is still
called infeasible.

Files you may change: `Sources/ZTronLPSimplex/*`, and test files (new ones of your own;
existing ones only as the rules allow). Not `Sources/ZTronLPCore/*`.

Your final message: at most 45 lines, in the form the rules give.

## Added 2026-12-25, after §13.17 item 106 (part of this brief)

- Since 06:10 UTC on 2026-12-25 the default LP presolve leaves a near multiple of a column
  to the engine (`Presolve.Options.nearDuplicateColumns == .left`, item 106). The engines
  now get nearly parallel columns that rule P8 took before. That is the class of your
  findings (nearly parallel rows or columns, duals near 1e10), and two things of it are
  in the package as tests:
  - `SeededNearMultiples.problem(seed)`
    (`Tests/ZTronLPSimplexTests/DefaultLeavesNearMultiplesTests.swift`; the interior point's
    test target has a copy): 400 seeded problems, each written from a point. Without
    presolve, and by the default, the dual simplex ends 75 of them in a numerical failure,
    the primal method 72, the interior point 21. Those counts are pinned within 3 in
    `onTheSeededNearMultiplesTheDefaultAnswersAsWithoutPresolve` (both targets). Measure
    the family before and after your change and report the three counts, and which
    failures they are. If your repair moves a count by more than 3 the pin turns red:
    that is expected; say so, and read the pin again in your kit with the old value kept
    in a comment (the pins are measurements, not findings).
  - `RepairPRE15SimplexFindingTests.aProblemWhosePointNeedsAllOfThreeNearMultiplesIsAnswered`
    (red, both methods): the model of the review's finding A, which the engine alone ends
    in "infeasibility was concluded, but no dual ray proves it". It is not one of this
    brief's findings; report what your repair does to it.
- A caution from that measurement: on the seeded family an "optimal" objective that is a
  few millionths of its size above the objective of the planted point is no finding. In
  exact arithmetic the excess is the duals of the answer (1e10) times the rounding of the
  row sums at the two points (`handoff/run-2026-12-23/pre15L/above-planted.txt`,
  `probe/above.py`). Check a suspected wrong optimum in exact arithmetic before you write
  a test for it.
- The machine is shared with other projects' test runs (load averages of 20 to 42 on 8
  processors were read today). A red name in a whole-target run that is in no file you
  touched is asked alone before you judge it; say the load average beside your timings.
