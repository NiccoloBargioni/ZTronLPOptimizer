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

    // MARK: - Tableau rows

    /// `Tableau.smallestCertifiedProduct`: 2⁻⁹⁶⁸, the magnitude below which a product is not
    /// taken for exact on the word of its remainder.
    /// Protects: a row's error from a remainder that rounded to 0 and so proved nothing.
    static let smallestCertifiedProduct = 0x1p-968
}
