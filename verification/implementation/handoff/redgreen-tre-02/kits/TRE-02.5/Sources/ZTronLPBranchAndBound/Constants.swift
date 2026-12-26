// The named constants of the ZTronLPBranchAndBound target (specification v0.2 §13.14, DEF-14), in
// one place, each with what it protects. The names the code uses (`Cut.gomoryRelaxation`,
// `IncumbentRule.roundoff`, …) read their values from here; their own comments say how they are
// used. These are the ones DEF-14.4 and DEF-14.5 found; the group's review found
// `Cut.exactProductFloor` (2⁻⁹¹⁸, `Cuts/Cut.swift`) left out, and it is still where it was. A
// `Protects:` line that the code's own comments do not state is marked as an inference.
//
// `Scripts/lint.sh` allows a floating literal with a negative exponent (`1e-9`) in `Sources/` only
// in a file named `Constants.swift`, in a file-scope `struct Tolerances` or `extension Tolerances`,
// or as many times per file as `Scripts/tolerance-allowlist.txt` still lists. The allowlist only
// shrinks: its write mode refuses to grow it.

enum BranchAndBoundConstants {
    // MARK: - Incumbents and cutoffs

    /// `IncumbentRule.roundoff`: the allowance for rounding, relative to the magnitudes a value
    /// is computed from: 1e4 units in the last place, 2.2e-12.
    /// Protects: a feasible point with large values from being refused for the rounding of
    /// A·x or of the LP solve behind it, while staying below one unit of integer data up to
    /// 4.5e11.
    static let roundoff = 1e4 * Double.ulpOfOne

    /// `BranchAndBound.costLatticeTolerance`: how far a cost may be from a multiple of the
    /// objective step, relative to the cost at the scale tested: 8 units in the last place.
    /// Protects: the cutoff by a whole objective step from being taken on costs that are not
    /// on the lattice up to rounding.
    static let costLatticeTolerance = 8 * Double.ulpOfOne

    // MARK: - Propagation at the nodes (specification v0.2 §8.8)

    /// `BranchAndBound.propagateRoot` and the propagation of a node: the work one call of
    /// `LinearPropagator.propagate(workLimit:)` may do in the search, in passes over the matrix
    /// of the searched problem (`workLimit: 10·nnz`).
    /// Protects: the search from a propagation without end on rows that move a bound by one
    /// unit a pass (the creeping `LinearPropagator.propagate` describes), and a node from
    /// costing more than a fixed number of passes before its LP.
    static let nodePropagationWorkFactor = 10

    // MARK: - Dual proofs (specification v0.2 §8.9)

    /// `DualProofRow.cleaned`: a coefficient below this fraction of the row's largest, in
    /// absolute value, is dropped and its largest value moved into the constant.
    /// Protects: the propagation of a pooled row from a term that is rounding noise of the
    /// sum `Aᵀy` and whose bound would be read as if it carried information. The number of
    /// row CUT-03.4; that it suits a row of a ray is an inference.
    static let dualProofDropRatio = 1e-12

    /// `DualProofRow.cleaned`: a row with at most this many terms is never refused for its
    /// length.
    /// Protects: small problems, on which n / `dualProofSupportDivisor` is a handful of
    /// columns, from keeping no row at all. The number of §8.9.
    static let dualProofSupportFloor = 50

    /// `DualProofRow.cleaned`: a row with more terms than the number of structural columns
    /// divided by this (and more than `dualProofSupportFloor`) is refused.
    /// Protects: a node from paying, for every pooled row, a pass over a fifth of the
    /// columns; a dense aggregate also tightens little. The number of §8.9.
    static let dualProofSupportDivisor = 5

    /// `DualProofRow.cleaned`: a row whose largest coefficient is more than this many times
    /// its smallest, in absolute value, is refused.
    /// Protects: the bounds a propagation derives from a row in which the small terms are
    /// below the rounding of the large ones. The number of §8.9; a judgement, not a proof.
    static let dualProofMaximumSpan = 1e8

    /// `DualProofRow.cleaned`: the constant of a kept row falls by this times
    /// (1 + |constant|).
    /// Protects: a feasible point from a row whose coefficients and constant are rounded
    /// sums; the relaxation is far above one rounding of each and keeps the row valid
    /// (`DualProofs.lean`, `R4f_relax`). The number of §8.9; that it covers the multipliers
    /// of a ray whose rows are satisfied only within the feasibility tolerance is not shown.
    static let dualProofRelaxation = 1e-9

    /// `DualProofPool.capacity`: the rows a pool holds at most.
    /// Protects: a node from a pass over more rows than this before its LP, and the copy a
    /// worker takes of the pool from growing with the length of the search. The number of
    /// §8.9, until DEF-06 supplies it.
    static let dualProofPoolCapacity = 1_000

    /// `DualProofPool.idleLimit`: the nodes after which a row that has tightened no bound and
    /// closed no node leaves the pool (§8.9; the ageing is row TRE-03.5's).
    /// Protects: the pool from rows of a part of the tree the search has left. The number of
    /// §8.9, until DEF-06 supplies it.
    static let dualProofIdleLimit = 500

    /// `DualProofPool.add`: two rows on the same columns are one row when, each divided by
    /// its largest coefficient in absolute value, their coefficients differ by at most this
    /// and their constants by at most this times the larger of 1 and their sizes.
    /// Protects: the pool from one slot for every node that finds the same combination of
    /// rows again, with multipliers that differ in their last digits or by a factor. The
    /// number of row TRE-02.4.
    static let dualProofDuplicateTolerance = 1e-9

    // MARK: - Strong branching

    /// `TreeSearch.probeIterationLimit`: the simplex iterations of one strong-branching probe
    /// (§9.5).
    /// Protects: a node from spending without bound on its probes.
    static let probeIterationLimit = 50

    /// `TreeSearch.maxProbedCandidates`: the unreliable candidates strong-branched at one node.
    /// Protects: as `probeIterationLimit`, over the candidates of a node.
    static let maxProbedCandidates = 8

    // MARK: - Gomory cuts (§6.5)

    /// `GomoryCuts.minFraction`: the smallest fraction f₀ of a row's right-hand side a cut is
    /// derived from.
    /// Protects: a cut from rounding errors of its row multiplied by more than 100, and from a
    /// right-hand side that is an integer with noise on it.
    static let minFraction = 0.01

    /// `GomoryCuts.maxFraction`: the largest such fraction.
    /// Protects: the same at the other end, where coefficients are divided by 1 − f₀.
    static let maxFraction = 0.99

    /// `GomoryCuts.fractionSlack`: the allowance with which the ends of [minFraction,
    /// maxFraction] are compared. Not a tolerance of §6.5.
    /// Protects: the range from being closed for some integer parts and open for others, for
    /// values below 2²⁴ in magnitude.
    /// Read also by `MIRCuts.startRows` (CUT-21.1), as the unit in which two rows are equally
    /// fractional: a change here reorders the rows that the MIR cuts start from.
    static let fractionSlack = 1e-9

    /// `GomoryCuts.termFloor`: the fraction of the largest coefficient of a Gomory cut's row
    /// below which a term is dropped, raised to that fraction or, on a structural column
    /// without a range, left to §6.7 (§6.5 step 3, "small terms"): 2 / `maxDynamism`, which
    /// is fl(2 / 1e6), a little below 2e-6.
    /// Protects: a cut from being rejected for the spread of its coefficients (§6.7) on the
    /// account of its noise terms, those of the basic columns, which are 1e-16 of the
    /// others: after the small terms every coefficient is at this fraction of the largest,
    /// rounded to nearest, or above, but those of structural columns without a range, which
    /// keep their own and are settled by §6.7 after the logicals are substituted (CUT-06).
    /// Over the others the largest is a little more than 5e5 times the smallest, about half
    /// of `maxDynamism`.
    static let termFloor = 2 / maxDynamism

    // MARK: - Cuts (§6.7)

    /// `Cut.floorRatio`: the fraction of a cut's largest coefficient magnitude below which a
    /// coefficient is dropped or raised to that fraction (§6.7): 2 / `maxDynamism`, which is
    /// fl(2 / 1e6), a little below 2e-6. The number of `termFloor`, used on the cut in the
    /// space of the structural columns.
    /// Protects: a cut from being rejected for the spread of its coefficients on the account
    /// of a small one, and the LP from a row whose entries span more than `maxDynamism`:
    /// after the cleaning the largest coefficient is a little more than 5e5 times the
    /// smallest, about half of `maxDynamism`.
    static let floorRatio = 2 / maxDynamism

    /// `Cut.maxDynamism`: the largest ratio of a cut's largest to its smallest coefficient
    /// magnitude.
    /// Protects: the basis from the ill-conditioning of a row with that spread.
    static let maxDynamism = 1e6

    /// `Cut.gomoryRelaxation`: how much the right-hand side of a Gomory cut is lowered, times
    /// 1 + |lower|.
    /// Protects: an integer point on the cut's boundary from being cut off by the rounding of
    /// a factorized basis.
    static let gomoryRelaxation = 1e-9

    /// `Cut.supportFloor`: a cut may have max(supportFloor, n / 2) terms.
    /// Protects: later factorizations and pricing passes from cuts denser than they gain.
    static let supportFloor = 100

    // MARK: - Knapsack cover cuts (§6.6)

    /// `KnapsackCoverCuts.minViolation`: what a cover cut's violation at the point it is
    /// separated from, `lower − a·x*`, must exceed for the cut to be kept (§6.6 step 3).
    /// Protects: a round from keeping a cover cut that the point violates by no more than
    /// the feasibility tolerance of the LP solve behind it, which the next solve would not
    /// have to repair (an inference: §6.6 gives the number and not its reason).
    static let coverMinViolation = 1e-6

    /// `KnapsackCoverCuts.oracleFeasibility`: f₀, the feasibility tolerance of the enumeration
    /// oracle of the tests (`IntegerEnumeration.feasibilityTolerance`, which a test holds it
    /// equal to): a column within 1e-9 of its bounds, a row within 1e-9·max(1, Σ|a·x|, |bound|).
    /// Protects: a cover cut from removing a point that oracle lists; with the search's own
    /// tolerances it makes the margin of the admitted knapsack row (`T10e_oracle`, for the
    /// rule as it is computed, then `T8_oracle` of `verification/lean/KnapsackTolerance.lean`).
    static let coverOracleFeasibility = 1e-9

    // MARK: - Mixed-integer rounding cuts (§6.10)

    /// `MIRCuts.vubTightness`: how near to its variable upper bound `u·y` a continuous column
    /// must be at the point, in absolute value, for that bound to be the one it is measured
    /// from in the bound substitution (§6.10 step 1, "tight at x*").
    /// Protects: nothing of a cut's validity, which holds for either bound; it decides which
    /// columns are substituted through their binary: those within this distance of `u·y`, in
    /// the column's own unit. It is not the tolerance of the LP solve behind the point: a row
    /// missed by τ puts the column τ over the size of its coefficient from `u·y`, and where
    /// `u·y` is above 2³³ one unit in the last place is more than this number. A column that
    /// misses the test is measured from a simple bound, which costs the cut strength alone.
    /// (§6.10 gives the number and not its reason.)
    static let mirVubTightness = 1e-6

    /// `MIRCuts.minFraction` and `MIRCuts.maxFraction`: the window of the fraction f of
    /// `b′/δ` in which a row is rounded for the divisor δ, `mirMinFraction ≤ f ≤
    /// mirMaxFraction` (§6.10 step 3).
    /// Protects: nothing of a cut's validity, which holds for every f in [0, 1); the numbers
    /// of the cut at the two ends of the formula (an inference: §6.10 gives the window and
    /// not its reason). The coefficients are divided by `1 − f`: within the window by 0.05
    /// at least, so that a cut's coefficients are at most 20 times those of the row divided
    /// by δ and what that row carries of rounding grows by no more; nearer to 1 they grow
    /// without bound. Near 0 the cut takes at most f off the right-hand side.
    static let mirMinFraction = 0.05
    static let mirMaxFraction = 0.95

    /// `MIRCuts.maxDivisors`: the most divisors a row is rounded for before the parts of the
    /// best one (§6.10 step 4).
    /// Protects: the time of a row. Each divisor is one rounding of the whole row, and the
    /// complementation pass asks for the list once per integer term strictly between its
    /// bounds.
    static let mirMaxDivisors = 6

    /// `MIRCuts.divisorTolerance`: how far two coefficients may be apart, relative to the
    /// larger, and be one divisor (§6.10 step 4, "distinct").
    /// Protects: the list of at most `mirMaxDivisors` from holding one divisor several times
    /// in coefficients that differ by rounding alone, each of which would give the same row
    /// again (an inference: the specification's row gives the number and not its reason).
    static let mirDivisorTolerance = 1e-9

    /// `MIRCuts.halvings`: what the best divisor is divided by for three rows more (§6.10
    /// step 4).
    /// Protects: nothing; it is the rule. A divisor that is a part of a coefficient makes
    /// that coefficient a whole number of divisors and can leave the right-hand side a
    /// fraction where the divisor itself left it none.
    static let mirHalvings: [Double] = [2, 4, 8]

    /// `MIRCuts.complementationGain`: by how much, in absolute value, the efficacy of the
    /// best rounding must rise for an integer term to stay complemented the other way (§6.10
    /// step 4).
    /// Protects: the pass from keeping a change for the rounding of an efficacy, which is a
    /// quotient computed to nearest: a term complemented either way can give the same cut,
    /// and two computations of its efficacy can differ in the last place (an inference: the
    /// specification's row gives the number and not its reason).
    static let mirComplementationGain = 1e-9

    /// `MIRCuts.rowTightness`: how much slack a side of a row may have at the point, relative
    /// to `max(1, |rhs|)`, and count as tight: for the rows an aggregation starts from and
    /// for the rows it adds (§6.10, "Aggregation").
    /// Protects: nothing of a cut's validity (a sum of rows of the problem holds whether they
    /// are tight or not); the search for a violated cut from rows that the point has slack
    /// on, whose aggregate has that slack too and is the harder to violate for it (an
    /// inference: §6.10 has "tight at x*" and the specification's rows give the number and
    /// not its reason). It is relative to the right-hand side alone: a row whose terms are
    /// large beside its side is read more strictly than the solver that produced the point
    /// reads it.
    static let mirRowTightness = 1e-6

    /// `MIRCuts.minFractionality`: how far from an integer the value of an integer column
    /// must be at the point for a row that holds it to be one an aggregation starts from
    /// (§6.10, "holds an integer column with a fractional value").
    /// Protects: nothing of a cut's validity; the rounds from starting at rows whose integer
    /// columns the search takes as integral (the number is the default of
    /// `Tolerances.integrality`; the specification's row gives none).
    static let mirMinFractionality = 1e-6

    /// `MIRCuts.boundDistance`: how far from both of its bounds, in absolute value, a
    /// continuous column must be at the point for the aggregation to cancel it with another
    /// row (§6.10, "strictly between its bounds").
    /// Protects: nothing of a cut's validity; the aggregation from spending one of its
    /// `mirMaxAggregation` rows on a column that the bound substitution takes care of: a
    /// column at a bound is the distance 0 from it and leaves the cut's violation as it is,
    /// and one that a solver left within its tolerance of a bound is such a column (an
    /// inference: the specification's row gives the number and not its reason). Absolute, in
    /// the column's own unit, as `mirVubTightness` is.
    static let mirBoundDistance = 1e-6

    /// `MIRCuts.maxAggregation`: the most rows an aggregation adds to the row it starts from
    /// (§6.10, "Aggregation").
    /// Protects: the time of a start row, which is one `mirCut` per row added and one for
    /// the start, each on a base as long as the rows used together; and the cuts from the
    /// length of such a base (an inference: §6.10 gives the number and not its reason).
    static let mirMaxAggregation = 4

    /// `MIRCuts.minViolation`: by how much, in absolute value on the structural columns, the
    /// point must violate a cut of an aggregation for the cut to be returned.
    /// Protects: the cut loop from cuts that the point violates by a rounding of the way
    /// back alone (in the substituted space the violation was above 0; the cut's own is that
    /// up to rounding); the least efficacy of `Cut.clean` is asked later and is relative to
    /// the cut's norm (an inference: the specification's row gives the number and not its
    /// reason).
    static let mirMinViolation = 1e-6

    // MARK: - Selection (§6.7)

    /// `CutPool.identityTolerance`: how far two coefficients or two right-hand sides may be
    /// apart, relative to the larger, in two cuts of a round that are stored as one.
    /// Protects: a round from counting one inequality twice, in two cuts that differ by
    /// rounding alone. (What keeps such a pair out of the LP is the parallelism filter of the
    /// selection; this does so where that filter is off.)
    static let cutIdentityTolerance = 1e-9

    // MARK: - The bound of a node and of a re-solve (§4.4, §6.3)

    /// `CutLoop.boundBox`, and the reach of the engines a search makes (`Simplex.makeNodeEngine`):
    /// where a column has no bound on one side, and for a node none that the rows imply, a dual
    /// bound reads one this many times as far from 0 as the point of the solve (or as 1, where
    /// the point is nearer).
    /// Protects: the search from a bound above the optimum. It is right while an optimal
    /// solution lies in that box (`L4` of `verification/lean/LoopBound.lean`; `N3` of
    /// `NodeReach.lean`). Of 4,831 re-solves of wide scale the engine's bound failed on 66 (10
    /// above a point of the LP, 56 missing); a factor of 10 leaves 7 above, 1,000 leaves 3 and
    /// 1,000,000 leaves 1. The price, on netlib: 1e-11 of the bound at 1,000, 1e-8 at 1,000,000.
    static let boundBox = 1_000.0

    // MARK: - The cut loop (§6.3)

    /// `CutLoop.resolveNodeBudgets`: the iterations one re-solve of the cut loop may take, in
    /// budgets of a node LP (max(1,000, 10·(m + n))).
    /// Protects: the search from a cut loop that spends without bound on one LP, while a round
    /// of up to a hundred rows gets more pivots than the one bound change of a node (the
    /// second half an inference: §6.3 gives the number and not its reason).
    static let resolveNodeBudgets = 4

    /// `CutLoop.propagationPasses`: the passes over the matrix that the propagation of the
    /// column bounds for the Gomory cuts may take (§6.5 step 2).
    /// Protects: the root from rows whose bounds creep. The number of §8.8 for a node and of
    /// `CoreConstants.impliedBoundPasses`; that it suits the root as well is an inference.
    static let cutPropagationPasses = 10

    /// `CutLoop.stallTolerance`: how little a round may move the bound, relative to
    /// max(1, |the bound after it|), to count as stalled (§6.3).
    /// Protects: the root from rounds that add rows to every later LP and gain nothing.
    static let cutStallTolerance = 1e-4

    /// `CutLoop.stalledRounds`: how many stalled rounds in a row end the loop (§6.3).
    /// Protects: the loop from ending on one round that only prepares the next (an inference:
    /// §6.3 gives the number and not its reason).
    static let cutStalledRounds = 3

    // MARK: - Clique cuts (§6.11)

    /// `CliqueCuts.literalFloor`: the value a literal has to exceed at the point of the
    /// relaxation to be taken by the clique separator, as a seed and as a member (§6.11).
    /// Protects: the separator from growing cliques out of literals that are 0 at the point
    /// and add nothing to a clique's sum there (an inference: §6.11 gives the number and not
    /// its reason).
    static let cliqueLiteralFloor = 0.05

    /// `CliqueCuts.minViolation`: a clique cut is kept when the point misses it by more than
    /// this (§6.11). Absolute: the cut's coefficients are ±1.
    /// Protects: the round from cuts that the point of the relaxation meets up to the
    /// engine's rounding, which would be rows that cut nothing off (an inference: §6.11 gives
    /// the number and not its reason).
    static let cliqueMinViolation = 1e-6

    // MARK: - Tableau rows

    /// `Tableau.smallestCertifiedProduct`: 2⁻⁹⁶⁸, the magnitude below which a product is not
    /// taken for exact on the word of its remainder.
    /// Protects: a row's error from a remainder that rounded to 0 and so proved nothing.
    static let smallestCertifiedProduct = 0x1p-968

    // MARK: - Feasibility Jump (§8.3)

    /// `FeasibilityJump.samples`: how many columns with a positive score are drawn for one
    /// move; the best of them moves (§8.3).
    /// Protects: a step from a scan of every column with a positive score. The number of
    /// HiGHS (`maxMovesToEvaluate`); that a sample of this size is enough is an inference:
    /// §8.3 gives the number and not its reason.
    static let feasibilityJumpSamples = 25

    /// `FeasibilityJump.randomMoveProbability`: the probability that a move takes the first
    /// column drawn, whatever its score (§8.3).
    /// Protects: the search from taking the same best moves into the same local minimum time
    /// after time (an inference: §8.3 gives the number, the `randomVarProbability` of HiGHS,
    /// and not its reason).
    static let feasibilityJumpRandomMoveProbability = 0.001

    /// `FeasibilityJump.incrementGrowth`: what the increment of the weights is multiplied by
    /// at every local minimum (§8.3).
    /// Protects: the search from a local minimum it returns to: a row violated at a later
    /// minimum gains more weight than one violated at an earlier one, so the weights of old
    /// minima fade beside the new (an inference: §8.3 gives the number and not its reason).
    static let feasibilityJumpIncrementGrowth = 1.01

    /// `FeasibilityJump.weightLimit`: the weight above which every weight is rescaled (§8.3).
    /// Protects: the weights and the scores, sums of products of weights, from overflowing as
    /// the increment grows without end. The number of HiGHS.
    static let feasibilityJumpWeightLimit = 1e20

    /// `FeasibilityJump.weightRescale`: what every weight, the increment and the objective
    /// weight are multiplied by when a weight is above the limit (§8.3).
    /// Protects: the same sums: one factor for all keeps the order of the scores, and the
    /// reciprocal of the limit brings the largest weight back near 1. The number of HiGHS.
    static let feasibilityJumpWeightRescale = 1e-20

    /// `FeasibilityJump.stallDivisor`: a run ends once more than its budget divided by this
    /// has been spent without a lower violation at unit weights than the run has seen (§8.3:
    /// "a quarter of its budget").
    /// Protects: the budget of a search from a run that has stopped getting nearer a feasible
    /// point; what is left goes to a restart from the run's best point.
    static let feasibilityJumpStallDivisor = 4

    /// `FeasibilityJump.baseWork`: the work a search of effort 1 may do whatever the size of
    /// the problem (§8.3: "effort × (1,000,000 + 200·nnz)").
    /// Protects: a small problem from a search that ends before it has left its start, and
    /// the solve from a heuristic without an end. The number of §8.3, after Spoorendonk
    /// (2026); that it suits is an inference.
    static let feasibilityJumpBaseWork = 1_000_000

    /// `FeasibilityJump.workPerNonzero`: the work a search of effort 1 may do more for every
    /// stored entry of the matrix (§8.3).
    /// Protects: a large problem from a search too short to visit its entries more than a
    /// few times; the budget stays proportional to the size, so the heuristic's share of a
    /// solve does not grow with it. The number of §8.3; that it suits is an inference.
    static let feasibilityJumpWorkPerNonzero = 200

    /// `FeasibilityJump.minimumImprovement`: a candidate is kept when its objective is lower
    /// than the best kept by more than this, relative to the larger of 1 and its magnitude.
    /// Protects: the list of candidates from one entry for every local minimum of a search
    /// that improves by a hair, each a copy of the point. The number of HiGHS
    /// (`kMinRelativeObjectiveImprovement`).
    static let feasibilityJumpMinimumImprovement = 1e-4

    /// `FeasibilityJump.checkInterval`: the work after which a run makes its gate look at the
    /// clock and the stop flag whatever the gate's own count (§3.2, liveness).
    /// Protects: the stop of a run whose steps differ in cost by orders of magnitude. The
    /// gate counts calls, not work: after a stretch of cheap steps it reads the clock only
    /// every 64th call, and 64 costly steps then pass before a deadline is seen. HiGHS
    /// spaces its own check by work in the same way (`CALLBACK_EFFORT`, `feasibilityjump.hh`,
    /// line 787), every 500,000. That number is not taken: 500,000 work is about 20 ms in an
    /// optimized build and about 2 s in an unoptimized one (a step of 250,515 work on a model
    /// of 200,257 nonzeros was measured at 10.4 ms and at about 1 s), above the 0.8 s the
    /// liveness tests give a stop there. 10,000 work is under half a millisecond optimized,
    /// within the gate's own aim of a look about every millisecond, and about 40 ms
    /// unoptimized. That it suits another machine is an inference.
    static let feasibilityJumpCheckInterval = 10_000
}
