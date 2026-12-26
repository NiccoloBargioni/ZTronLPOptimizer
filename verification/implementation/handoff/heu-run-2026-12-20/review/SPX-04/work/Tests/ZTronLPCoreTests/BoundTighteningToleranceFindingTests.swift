import Testing
import ZTronLPNumerics
@testable import ZTronLPCore

/// Findings of the session on group PRE-21 (2026-12-15), from the whole-suite rehearsal of
/// step 21.6 in a scratch copy: with M1 among the default rules, branch and bound answered
/// wrongly on models that older tests pin. Kept red on purpose, at the level of the presolve
/// with the rule named, so that they fail whether or not the rule is among the defaults.
/// Nothing is repaired without the owner's word.
@Suite struct BoundTighteningToleranceFindingTests {
    typealias Rules = Presolve.Options.Rules
    static let withM1 = Rules.all.union(.boundTightening)
    static let withoutM1 = Rules.all.subtracting(.boundTightening)

    /// The integer snap is tighter than the tolerance the search admits points at.
    ///
    /// min −x, x integer in [0, 1], y in [0, 1], `x + y ≤ 1 − 5e-7`, at a feasibility
    /// tolerance of 1e-6 (`Tolerances().scaled(by: 10)`; the model of
    /// `ScaledSearchToleranceFindingTests`). The point x = 1, y = 0 misses the row by 5e-7:
    /// feasible at that tolerance, and the search admits it (finding F1 of DEF-14, repaired
    /// on the owner's word). M1 computes x ≤ 0.9999995 and rounds with its own absolute snap
    /// of 1e-9: `floor(0.9999995 + 1e-9)` = 0. The root presolve then fixes x at 0 and branch
    /// and bound answers 0 where it answered −1 (seen in the rehearsal, both node engines).
    /// HiGHS 1.16.1 (its tolerance is 1e-6) answers −1 with and without its presolve.
    @Test func theSnapKeepsAnIntegerPointThatIsFeasibleWithinTheTolerance() {
        let lp = CompiledLP(
            a: SparseCSC.fromTriplets(rows: 1, cols: 2, [(0, 0, 1.0), (0, 1, 1.0)]), c: [-1, 0],
            xl: [0, 0], xu: [1, 1], rl: [-.infinity], ru: [1 - 5e-7], integerColumns: [0])
        let scaled = Tolerances().scaled(by: 10)
        let violation = lp.maxViolation(at: [1, 0])
        #expect(violation.rows <= scaled.primalFeasibility && violation.bounds == 0)
        let pre = Presolve.run(lp, tolerances: scaled, mode: .boundsOnly, options: .init(rules: Self.withM1))
        #expect(pre.outcome == .reduced)
        #expect(pre.reduced.xu[0] == 1, "M1 leaves x ≤ \(pre.reduced.xu[0]): the point x = 1, y = 0 of the search is cut off")
    }

    /// M1 judges a row against a bound otherwise than the package decided on 2026-12-14.
    ///
    /// `1000·z ≥ 1000.000001` with z in [0, 1]: the row asks for 1.000000001, outside the
    /// bound by 1e-9, less than the tolerance. The pick of 2026-12-14 (the owner: "make the
    /// same pick as HiGHS there too"): the column takes the row's value, which the
    /// singleton-row rule does, and the run is `.reduced` with z fixed at 1.000000001. M1
    /// runs before that rule and takes the row too: it writes the crossing,
    /// `normalizeBounds` fixes the column at the midpoint, 1.0000000005, and the
    /// singleton-row rule then judges the row against a fixed column, which it misses by
    /// 5e-7 in the row's units: the presolve answers "infeasible". In the rehearsal branch
    /// and bound answered "infeasible" on this model and on four more of
    /// `RowAgainstABoundEngineTests`, on `0.7·z ≥ 7e11` with z ≤ 1e12, and on the model of
    /// `ReviewPRE16GroupBranchAndBoundFindingTests` ("bound tightening found the model
    /// infeasible: column x1 has lower bound 1.000000001 above upper bound 1.0000000005").
    @Test func aRowAgainstABoundIsJudgedWithM1AsWithoutIt() {
        let lp = CompiledLP(
            a: SparseCSC.fromTriplets(rows: 1, cols: 1, [(0, 0, 1000.0)]), c: [1],
            xl: [0], xu: [1], rl: [1000.000001], ru: [.infinity])
        let without = Presolve.run(lp, mode: .boundsOnly, options: .init(rules: Self.withoutM1))
        let with = Presolve.run(lp, mode: .boundsOnly, options: .init(rules: Self.withM1))
        // Without M1: the pick as it stands.
        #expect(without.outcome == .reduced)
        #expect(without.reduced.xl == [1000.000001 / 1000] && without.reduced.xu == [1000.000001 / 1000])
        // The finding: with M1 the answer is another one.
        #expect(with.outcome == without.outcome, "with M1 the presolve answers \(with.outcome)")
    }
}
