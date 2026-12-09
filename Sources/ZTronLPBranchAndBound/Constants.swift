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

    /// `GomoryCuts.fractionRounding`: 2⁻⁵⁴, what the fraction of a right-hand side in
    /// (−0.5, 0) may be off by. Not a tolerance.
    /// Protects: the cut's relaxation from leaving out the one rounding of its fraction.
    static let fractionRounding = 0x1p-54

    // MARK: - Cuts (§6.7)

    /// `Cut.dropRatio`: the fraction of the cut's largest coefficient below which a
    /// coefficient is dropped.
    /// Protects: the LP from rounding noise of the separator as ill-scaled row entries.
    static let dropRatio = 1e-12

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

    // MARK: - Tableau rows

    /// `Tableau.hopelessRowError`: the row error at which a tableau row is not handed out
    /// (§6.5 step 1). A short-cut, not a judgment of the row.
    /// Protects: the separators from the work of a row whose error is that large; the code
    /// calls the guard a short-cut that changes no outcome. The same test keeps out a row whose
    /// error is not finite.
    static let hopelessRowError = 0.5

    /// `Tableau.smallestCertifiedProduct`: 2⁻⁹⁶⁸, the magnitude below which a product is not
    /// taken for exact on the word of its remainder.
    /// Protects: a row's error from a remainder that rounded to 0 and so proved nothing.
    static let smallestCertifiedProduct = 0x1p-968
}
