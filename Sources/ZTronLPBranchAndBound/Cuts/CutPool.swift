// The cuts of one separation round: identical ones made one, the rest put in order and
// selected (specification v0.2 §6.7, "Selection").

/// The cuts of one separation round (§6.7). `add` stores them, `ordered`
/// puts them in order and `select` chooses those that go into the LP.
///
/// Every cut stored is valid by itself, so leaving one out is always valid: nothing here
/// changes a cut, and no choice made here can make an answer wrong. What the pool decides is
/// which rows the next LP carries, so its answers are the same from one run to the next: they
/// depend on the cuts and on the order in which they were added, on nothing else.
struct CutPool: Sendable {
    /// The cuts stored, in the order in which they were added.
    private(set) var cuts: [Cut] = []
    /// Where in `cuts` the cuts on a list of columns are. Read by key only: the order of a
    /// dictionary changes from run to run.
    private var positions: [[Int32]: [Int]] = [:]

    /// §6.7: how far two coefficients, or two right-hand sides, may be apart, relative to the
    /// larger in magnitude, in two cuts that count as one.
    static let identityTolerance = BranchAndBoundConstants.cutIdentityTolerance

    /// The number of cuts stored.
    var count: Int { cuts.count }

    /// Stores `cut`, unless a stored one is identical to it (`areIdentical`): **the first of
    /// two identical cuts stays**, with its family and its efficacy, as in the cut pool of
    /// HiGHS, and the later one is left out.
    ///
    /// "Equal to 1e-9" is not transitive, so what is stored can depend on the order of the
    /// calls: coefficients 1, 1 + 8e-10 and 1 + 16e-10 added in that order leave two cuts, and
    /// one when the second comes first (`S4_order_dependent` of
    /// `verification/lean/CutSelection.lean`). Where no two different cuts are identical, all
    /// are stored whatever the order (`S5a`), and the selection is the same (`S7`). A caller
    /// that wants the same cuts from run to run adds them in the same order.
    ///
    /// A cut with a NaN or an infinity among its numbers is not stored, and only `count` tells
    /// the caller: such a cut is no row of an LP, and a NaN has no place in an order.
    /// `Cut.clean` rejects them, but for an efficacy that overflowed to +∞ (`1e-300·x0 ≥ 1e10`);
    /// leaving that cut out is valid as well.
    ///
    /// Cost: one comparison with every stored cut on the same columns, so n distinct cuts on
    /// one list of columns take n²/2 of them.
    mutating func add(_ cut: Cut) {
        guard cut.isFinite, cut.efficacy.isFinite else { return }
        let candidates = positions[cut.columns, default: []]
        if candidates.contains(where: { CutPool.areIdentical(cuts[$0], cut) }) { return }
        positions[cut.columns, default: []].append(cuts.count)
        cuts.append(cut)
    }

    /// Whether two cuts count as one (§6.7): the same columns, and the coefficients and the
    /// right-hand sides pairwise equal to `identityTolerance`, relative. The family and the
    /// efficacy are not compared. A cut and a multiple of it are not identical: their cosine
    /// is 1, and the selection skips the second where its parallelism filter is on.
    static func areIdentical(_ a: Cut, _ b: Cut) -> Bool {
        func near(_ p: Double, _ q: Double) -> Bool {
            abs(p - q) <= identityTolerance * max(abs(p), abs(q))
        }
        return a.columns == b.columns && near(a.lower, b.lower)
            && zip(a.coefficients, b.coefficients).allSatisfy(near)
    }

    /// The stored cuts, most efficacious first (`precedes`). The order is total on cuts that
    /// differ in any field (`S1_total` of `verification/lean/CutSelection.lean`), and no two
    /// stored cuts are equal in all of them, so the array is determined by the cuts stored,
    /// whatever order they came in (`S2_sorted_perm_eq`).
    func ordered() -> [Cut] {
        cuts.sorted(by: CutPool.precedes)
    }

    /// Whether `a` comes before `b`: by efficacy, the higher first; then by family, in the order
    /// in which `CutFamily` declares them; then by the columns, lexicographically (a list that
    /// begins another comes before it); then by the right-hand side, the lower first; then by
    /// the coefficients, lexicographically. The first alone matters for strength; the others are
    /// there so that no two cuts are left to the sorting algorithm.
    static func precedes(_ a: Cut, _ b: Cut) -> Bool {
        // Exhaustive: a new family does not compile until it has a place.
        func rank(_ family: CutFamily) -> Int {
            switch family {
            case .gomory: return 0
            case .knapsackCover: return 1
            case .mir: return 2
            case .clique: return 3
            }
        }
        if a.efficacy != b.efficacy { return a.efficacy > b.efficacy }
        if a.family != b.family { return rank(a.family) < rank(b.family) }
        if a.columns != b.columns { return a.columns.lexicographicallyPrecedes(b.columns) }
        if a.lower != b.lower { return a.lower < b.lower }
        return a.coefficients.lexicographicallyPrecedes(b.coefficients)
    }

    /// The cuts of the round that go into the LP (§6.7): those of `ordered()`, each skipped
    /// when its cosine with a cut **already chosen**, as `Cut.cosine(with:)` of the chosen cut
    /// computes it, exceeds `options.maxParallelism`, until
    /// `options.maxCutsPerRound` are chosen. A skipped cut skips no other.
    ///
    /// The options are read as `Cuts.normalized` gives them. At a `maxParallelism` of 1 or more
    /// the filter is off, and no cosine is looked at: that of two parallel cuts can be computed
    /// a little above 1. Opposite cuts, the two sides of one row, have cosine −1 and are both
    /// chosen.
    func select(_ options: Cuts) -> [Cut] {
        let options = options.normalized
        let filters = options.maxParallelism < 1
        var chosen: [Cut] = []
        for cut in ordered() {
            if chosen.count >= options.maxCutsPerRound { break }
            if filters && chosen.contains(where: { $0.cosine(with: cut) > options.maxParallelism }) { continue }
            chosen.append(cut)
        }
        return chosen
    }
}
