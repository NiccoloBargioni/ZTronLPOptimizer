// The named constants of the ZTronLPSimplex target (specification v0.2 §13.14, DEF-14), in one
// place, each with what it protects. The names the code uses (`SimplexEngine.stallWindow`,
// `Simplex.nearMissFactor`, …) read their values from here; their own comments say how they are
// used. These are the ones DEF-14.4 and DEF-14.5 found; the group's review found none left out in
// this target. A `Protects:` line that the code's own comments do not state is marked as an
// inference.
//
// `Scripts/lint.sh` allows a floating literal with a negative exponent (`1e-9`) in `Sources/` only
// in a file named `Constants.swift`, in a file-scope `struct Tolerances` or `extension Tolerances`,
// or as many times per file as `Scripts/tolerance-allowlist.txt` still lists. The allowlist only
// shrinks: its write mode refuses to grow it.

enum SimplexConstants {
    // MARK: - Pivots and ratio tests

    /// `SimplexEngine.fragilePivotFactor`: the fraction of the pivot tolerance down to which a
    /// ratio test that found no entry looks once more.
    /// Protects: a row or a step that only a small entry can repair or block from being read
    /// as a proof of infeasibility or of unboundedness.
    static let fragilePivotFactor = 1e-3

    /// `SimplexEngine.unverifiedRayPivotFactor`: how much the pivot tolerance is raised for
    /// the run that repeats an "unbounded" whose ray failed the check (§4.1).
    /// Protects: that run from resting its pivots on the small entries that gave the false ray.
    static let unverifiedRayPivotFactor: Double = 10

    /// `SimplexEngine.smallPivot`: the size below which a pivot element makes the residual
    /// check of §6.3 due at the top of the next iteration, in both loops.
    /// Protects: the basic values after an update through a small pivot from going unchecked
    /// until the next factorization.
    static let smallPivot = 1e-7

    // MARK: - Bound shifts and the return to phase 1

    /// `SimplexEngine.shiftLimitFactor`: the largest excess over a working bound that a bound
    /// shift absorbs, in feasibility tolerances relative to max(1, |bound|) (§4.9).
    /// Protects: the answer of the shifted problem; one shift moves a bound by at most this.
    static let shiftLimitFactor: Double = 100

    /// `SimplexEngine.phaseReturnLimit`: the returns from phase 2 to phase 1 one primal run
    /// may make before it ends as a numerical failure (§4.9).
    /// Protects: a run from going back and forth between the phases without end.
    static let phaseReturnLimit = 100

    // MARK: - Dual phase 1

    /// `SimplexEngine.artificialBound`: the magnitude of the artificial bounds of dual phase 1,
    /// in the scaled problem.
    /// Protects: the fallback start, taken when dual phase 1 hits its iteration limit: the
    /// boxes give every column two bounds, so the dual method can start from any basis. Why
    /// 1e6 and not another size, the code does not say.
    static let artificialBound = 1e6

    /// `SimplexEngine.phase1FreeBox`: the half-width of the box a free column or logical gets
    /// in dual phase 1, in the scaled problem (§4.5, §4.9). Must be positive.
    /// Protects: the size of the values in dual phase 1.
    static let phase1FreeBox: Double = 1000

    /// `SimplexEngine.phaseOneBudgetFactor`: the iterations dual phase 1 may spend on its
    /// subproblem, in multiples of rows + columns (§4.5, §4.9; a choice, §13.17 item 19).
    /// Protects: a start from spending without bound on a subproblem before the ±1e6 fallback
    /// takes over from the start's own basis.
    static let phaseOneBudgetFactor = 1

    // MARK: - Stalls and perturbation

    /// `SimplexEngine.stallWindow`: the iterations without growth of the objective after which
    /// the dual method reads its run as stalled (the 1,000 of `Simplex.Perturbation.onStall`).
    /// Protects: a dual degenerate run from pivoting in place without end before it perturbs.
    static let stallWindow = 1_000

    /// `SimplexEngine.stallProgress`: the growth of the objective, relative to 1 + |objective|,
    /// that counts as progress.
    /// Protects: the stall rule from reading growth at rounding level as progress.
    static let stallProgress = 1e-9

    /// `SimplexEngine.startPerturbationShare`: the share of the start basis's nonbasic reduced
    /// costs that are zero within the dual tolerance above which the dual method perturbs its
    /// costs before its first iteration (§4.6, §4.9).
    /// Protects: a run with a dual degenerate start from waiting `stallWindow` iterations for
    /// the perturbation.
    static let startPerturbationShare = 0.30

    /// `SimplexEngine.longCleanUpIterations`: the iterations of a clean-up after a perturbation
    /// past which it is reported, with a tenth of the rows, whichever is larger (§4.6, §4.9).
    /// Protects: the reader of a run's warnings; a clean-up past it is reported, not stopped.
    static let longCleanUpIterations = 500

    // MARK: - Refinement

    /// `SimplexEngine.refinedTolerance`: the feasibility tolerance the refinement pass aims
    /// for, on the scaled problem.
    /// Protects (an inference): an answer from keeping a violation, above rounding, that the
    /// refinement pass can still remove.
    static let refinedTolerance = 1e-10

    /// `SimplexEngine.refinementNoiseFactor`: how far above unit roundoff, relative to the size
    /// of its terms, a violation must lie to count as a property of the vertex.
    /// Protects: the refinement from chasing violations that are the arithmetic's own.
    static let refinementNoiseFactor = 1e4

    /// `SimplexEngine.residualRefinementPasses`: the most calls of `residualCorrection` on one
    /// answer (§4.3, §4.9).
    /// Protects: the solve from correcting one answer without end.
    static let residualRefinementPasses = 3

    /// `SimplexEngine.residualRefinementFall`: the factor by which the residual must fall from
    /// one correction to the next to earn another (§4.3, §4.9).
    /// Protects: the loop from spending its calls on a residual that no longer falls.
    static let residualRefinementFall: Double = 4

    // MARK: - The answer and the basis

    /// `Simplex.nearMissFactor`: how many times the tolerances an answer may miss on the
    /// problem as given and still be returned as optimal after the second run (§4.2, §4.9; a
    /// choice, and potentially a problematic one: §13.17 item 12).
    /// Protects: the caller from an answer returned as optimal that misses the problem as given
    /// by more than a small multiple of the tolerances.
    static let nearMissFactor = 10.0

    /// `Simplex.accounts(_:for:)`: how many times what the reduced answer violates the
    /// postsolved one may violate and still be the reduced answer's to answer for (§13.1, D1).
    /// Protects: a near miss that §4.2 kept from a third solve, without letting a small miss
    /// excuse what the postsolve added.
    static let carriedMissFactor = 2.0

    /// `Simplex.furtherRuns`: the feasibility tolerances of the runs that go on from the scaled run's answer
    /// where the run without scaling left none (§4.2), a hundredth of the default and a hundredth of that.
    /// Measured on 2026-12-28 at the 128 places of 11,820 seeded LPs, solved by both methods, where a presolved
    /// problem lost its answer so: the first gives a proved one at 74 of them, the second at 27 more.
    /// Protects: an answer that a factor of the scaling makes miss the problem as given from being lost to a
    /// run without scaling that goes in a circle.
    static let furtherRunTolerances = [1e-9, 1e-11]

    /// `Simplex.provedAnswer(inPlaceOf:first:on:context:sink:gate:)`: how many times the iterations of the
    /// scaled run one further run may take, `checkedRunIterations` at least. The other method can need more of
    /// them than the one that ended first: 1.8 times as many at most on the netlib models of the package. The runs
    /// that gave a proved answer at the places above took 63 at most, and 118 on the problems without presolve.
    /// Protects: the time of a solve whose further runs do not end either.
    static let furtherRunFactor = 3

    /// `Simplex.missBeyondTheCheck(_:on:)`, `Simplex.holdsByTheCheck(x:y:on:tolerances:)`: what the
    /// independent checker allows a bound or a row, times max(1, |bound|), and an objective,
    /// relative to it (§13.4).
    /// Protects: an answer that the checker accepts and its own duals prove from being lost to a
    /// second solve that ends without one (§13.1, D1), and the caller from one that is neither.
    static let checkTolerance = 1e-6

    /// `Simplex.withinTheCheck`, `Simplex.unboundedWithinTheCheck`: the most runs that look for a point the
    /// checker accepts after an answer whose point it refuses (§13.4): one on the problem as given, the
    /// others with the sides of the rows moved out, or after an "unbounded", where these runs have no costs,
    /// with every bound moved out or without the scaling. Measured on 2026-12-24 on 9,195 seeded LPs with
    /// both methods: three runs leave one optimum beyond the limit that the fourth brings within it.
    /// Protects: the solve from asking without end for a point that is not there.
    static let checkedRuns = 4

    /// `Simplex.withinTheCheck`, `Simplex.unboundedWithinTheCheck`: the most iterations of one of those runs.
    /// It is the most that the pass at tighter tolerances takes, which starts at an optimal basis too
    /// (§4.3); that pass takes less on a problem of few rows, twice their number and at least 50. Measured
    /// on 2026-12-24 on the 1,203 answers beyond the limit on those LPs: with that rule 23 of them stay
    /// farther out, five of these beyond the limit, and the runs take 0.18 of the iterations.
    /// Protects: the time of a solve whose second run does not come back to an optimum.
    static let checkedRunIterations = 500

    /// `Simplex.unboundedWithinTheCheck`: the feasibility tolerances and the pivot tolerance of a run that
    /// looks for a point behind an "unbounded" whose own the checker refuses (§13.4), a hundredth of the
    /// defaults, and the feasibility tolerances of the runs that go on from there with the costs. The runs
    /// move the bounds out by at most the limit less this, so with 1e-7 by 0.9 of it, and the nearest point
    /// of model 756 of the nearly parallel rows is at 0.92. Measured on 2026-12-25 on the 151 such answers of
    /// 114,390 seeded LP solves, 131 of which have a point that the checker accepts: one is found for 127, and
    /// the other four are the solves of one model.
    /// Protects: the caller from an "unbounded" at a point that is none, where there is one.
    static let unboundedPointTolerance = 1e-9

    /// `Simplex.unboundedWithinTheCheck`: the pivot tolerance of the runs with the costs that go on from an accepted
    /// point where no ray proves "unbounded" (§13.4). The ray of nearly parallel rows crosses one by an entry
    /// below the pivots of the solve, and the optimum is behind it. Measured on 2026-12-25 on the 105 such
    /// answers of 114,390 seeded LP solves, 38 of which have an optimum that the checker accepts once it is
    /// rounded to doubles, not by chance: all 38 are found, 30 of them with 1e-9, and no more with 1e-13.
    /// Protects: the caller from an "unbounded" that is none.
    static let behindTheRayPivot = 1e-11

    /// `Simplex.hasRayWithNoTolerance(beside:from:on:)`: the shares of the largest entry of a ray, and of the
    /// size of a row's terms along it, up to which an entry or a row's sum outside the basis is the rounding of 0
    /// (§13.4), tried in this order. Neither proves too much: what is taken as 0 rests at exactly 0, and the ray
    /// is the one that the basis has then. Measured on 2026-12-25 on 5,787 rays of seeded models with none in
    /// whole numbers beside them: the roundings are up to 1e-13 with 16 columns and up to 1e-12 with 80. What
    /// moves is above 1e-7, but for 38 of the nearly parallel rows, whose sums are 1e-11 to 1e-10 of their terms;
    /// the second share is for these.
    /// Protects: a right "unbounded" from being solved again, and from a warning, over a rounding.
    static let rayRoundings = [1e-9, 1e-12]

    /// `Simplex.mayFall(byMoreThan:on:reducedCosts:)`: how often the bound on what the objective can fall by along
    /// a ray is taken, each time with the one before (§4.2; `verification/lean/FallBound.lean`).
    /// Protects: an optimal answer from a run that looks for a ray, where a row whose multiplier has the wrong sign
    /// by a rounding seems to move columns whose costs hold them.
    static let fallBoundPasses = 3

    /// `Simplex.mayFall(byMoreThan:on:reducedCosts:)`: the units of roundoff on the terms of a reduced cost up to
    /// which its wrong sign is its rounding (§4.2). Measured on 2026-12-25 on 665 seeded LPs over 4, 6 and 8 decades
    /// that have an optimum: with it a ray is looked for behind 54 answers of the dual method and 44 of the primal one,
    /// without it behind 121 and 126, and with 64 behind 45 and 37; the 13 netlib problems of the tests need none
    /// either way. Of 141 answers beside a true fall past the tolerance it leaves none out, and 64 leaves out 10.
    /// Protects: the time of a solve beside large terms, from a run after every rounding.
    static let fallRounding = 8.0

    /// `Simplex.unlessItFallsForEver`: the most pivots of the run that looks for a ray beside an optimal answer (§4.2).
    /// Measured on 2026-12-25 on 200 seeded models with a thin fall: with 50 pivots allowed 123 rays were found, all of
    /// them within 23.
    /// Protects: the time of a solve whose answer leaves room for a ray and has none.
    static let rayIterations = 25

    /// `Simplex.cancelsExactly(_:of:weighedWith:)`: 2⁻⁹⁶⁸, the magnitude of a product from which on
    /// `twoProduct` keeps all that its rounding leaves out. A smaller one, which can lose an amount that is
    /// no double, decides nothing.
    /// Protects: a certificate from a multiplier that is called 0 and is not.
    static let exactProductFloor = 0x1p-968

    /// `Simplex.withTheBoundsThatRowsShow(_:)`: the most passes over the rows. A bound that is found
    /// can show the next, so a chain of rows takes one pass a row. A bound that would take more is not
    /// found, and a certificate that leans on it proves nothing: the answer stays as it was. The five
    /// certificates of 2026-12-24 took one pass.
    /// Protects: the time of a solve of a model with long chains of columns without bounds.
    static let shownBoundPasses = 20

    /// `Simplex.leavesOutAColumn(_:of:)`: the share of the sizes of its terms above which a multiplier
    /// that a certificate leaves out, because it leans on a bound its column does not have, is no
    /// rounding (§4.3). Measured on 2026-12-25 on 32,790 seeded LP solves: 610 certificates of
    /// "infeasible" are no proof with the bounds that the rows show. What they leave out is at most
    /// 1e-14 of its terms on 458 of them, and at least 1.4e-11 on each of the 50 where the run past the
    /// certificate found the optimum.
    /// Protects: the time of a solve that ends "infeasible" from a second run after every rounding.
    static let leftOutShare = 1e-12

    /// `Simplex.pastTheCertificate`: the feasibility tolerances and the pivot tolerance of the run past
    /// a certificate that leaves a column out, or past a claim of "infeasible" that has none, a hundredth
    /// of the defaults (§4.3). Measured on
    /// 2026-12-25 on the 150 runs of the same solves: 50 end at the optimum of a model that was called
    /// infeasible, and with the default tolerances 18 do. With those the run on model 1205 of the
    /// nearly parallel rows ends 10 % off the optimum, at a point that misses a row by 5e-8, where the
    /// certificate is worth 5e-7.
    /// Protects: the caller from an answer that a tolerance makes, where the certificate is worth
    /// little more than the tolerance.
    static let pastCertificateTolerance = 1e-9

    /// `Simplex.corrected(_:residual:solved:)`: the most corrections of one solution (§4.3). Each leaves
    /// about the condition number times 1.1e-16 of the one before.
    /// Protects: the check of a basis from correcting without end.
    static let mostCorrections = 12

    /// `Simplex.corrected(_:residual:solved:)`: how small the corrections of a solution have to become
    /// beside its largest value, 2⁻⁶⁰, a hundredth of the last place of a double (§4.3).
    /// Protects: the check of a basis from calling held what the rounding of its own solves hides.
    static let correctionFloor = 0x1p-60

    /// `Simplex.corrected(_:residual:solved:)`: the correction, beside the largest value of a solution, at
    /// which it is done, and the least error that it is taken to have: 2⁻⁹⁶, some thousand times what
    /// a sum in twice the precision rounds away (§4.3).
    /// Protects: a basic value that is at its bound, or a reduced cost that is 0, from being refused
    /// for the last place of that sum; and a solution that is a double from corrections that fall
    /// without end.
    static let correctionRounding = 0x1p-96

    /// `Simplex.denseBasisLimit`: the row count up to which `.automatic` picks the dense LU
    /// basis.
    /// Protects (an inference; the code says only that `.automatic` picks the dense LU up to
    /// this row count): a large basis from the dense factorization's cost, cubic in the rows in
    /// time and quadratic in memory.
    static let denseBasisLimit = 1_500

    // MARK: - Conclusion on kept factors (§5.11)

    /// `SimplexEngine.solveErrorEntries`: the most nonzero entries of the solution on which
    /// the solve error of the kept factors is measured (the 50 of HiGHS's
    /// `HEkk::factorSolveError`).
    /// Protects: the measure from growing with the basis beyond two solves with sparse
    /// right-hand sides.
    static let solveErrorEntries = 50

    /// `SimplexEngine.solveErrorSeed`: the state the generator of that measure starts from at
    /// every call (HiGHS seeds its own with 1).
    /// Protects: the measure, and the run that reads it, from depending on anything but the
    /// factorization and the basis.
    static let solveErrorSeed: UInt64 = 1

    // MARK: - Penalty crash (§5.15)
    //
    // The numbers of the penalty crash are chosen in §5.15 and its rows (group CRA-01), not
    // derived and not taken from another solver's code; the crash as a whole is judged by
    // G7's measurement alone.

    /// `PenaltyCrash.riseAllowance`: the rise of the penalty function h that the move of one
    /// column may show and still be kept, relative to 1 + |h| (the 1e-12 of row CRA-01.4;
    /// chosen there).
    /// Protects: a move whose change of h is zero but for rounding from being undone. It is
    /// also what a kept move may cost: k kept moves can raise h by at most k times this, times
    /// 1 + the largest |h| on the way (`runTol_bound` in verification/lean/PenaltyCrash.lean).
    static let penaltyCrashRiseAllowance = 1e-12

    /// `PenaltyCrash.retryFactor`: the part of a step that is tried, once, after the whole
    /// step raised h (§5.15: "undone and tried once at half the step, then dropped").
    /// Protects: nothing by itself; a point between 0 and the step keeps the step's model from
    /// rising (`between_nonpos`), and the retry too is measured.
    static let penaltyCrashRetryFactor = 0.5

    /// `PenaltyCrash.rounds`: the rounds of the crash; the multipliers and μ change at the end
    /// of each (the 6 of §5.15's schedule; chosen there).
    /// Protects: the work of the crash, with `penaltyCrashSweepsPerRound`: 30 sweeps, between
    /// 30 and 120 counted entries per entry of the matrix (`passes_thirty`).
    static let penaltyCrashRounds = 6

    /// `PenaltyCrash.sweepsPerRound`: the sweeps over the columns in one round (the 5 of
    /// §5.15's schedule; chosen there).
    /// Protects: the work of the crash, with `penaltyCrashRounds`.
    static let penaltyCrashSweepsPerRound = 5

    /// `PenaltyCrash.shrink`: what μ is divided by at the end of a round (the 10 of §5.15's
    /// schedule; chosen there). Over the six rounds μ falls to a millionth of its start, in
    /// doubles not to the last bit (`shrink_six` is the statement in exact arithmetic).
    /// Protects: nothing; it sets how fast the penalty on a row that is missed grows.
    static let penaltyCrashShrink: Double = 10
    /// `Simplex.defaultRebuildSolveErrorTolerance`: the largest solve error of a factorization
    /// with updates on which a method concludes without building it afresh (the default of
    /// HiGHS's `rebuild_refactor_solution_error_tolerance`).
    /// Protects: a conclusion from being read off an iterate computed through factors whose
    /// measured solve error is larger.
    static let rebuildSolveErrorTolerance = 1e-8
}
