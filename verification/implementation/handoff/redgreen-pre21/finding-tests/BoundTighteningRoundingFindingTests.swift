import Testing
import ZTronLPNumerics
@testable import ZTronLPCore

/// A finding of the session on PRE-21.2 (2026-12-14), written before the rule's code and
/// kept red on purpose: nothing is repaired without the owner's word.
///
/// Row PRE-21.2 rounds the bound that M1 computes for an integer column with an absolute
/// snap: upper `floor(v + 1e-9)`. That keeps every integer point only where the computed
/// value is within 1e-9 of the exact one (`verification/lean/BoundTightening.lean`:
/// `floor_round_valid`, and `floor_round_invalid_beyond_eps` for the converse). The
/// difference and the quotient behind `v` are each rounded to nearest, so the computed
/// value can lie one unit in the last place below the exact one, and from about 1e7 on
/// that unit is larger than 1e-9. The rule then cuts off an integer point that the row
/// allows.
///
/// The model: maximize x subject to `a·x + y ≤ ru`, x integer in [0, 1e9], y in [yl, 10].
/// In exact arithmetic `a·K + yl ≤ ru` with K = 60 242 702, so (K, yl) is feasible and
/// the exact bound on x is at least K. In doubles the quotient is 60242701.99999999, and
/// `floor(… + 1e-9)` is K − 1. Found by `handoff/redgreen-pre21/rounding-cutoff-probe.py`
/// (fractions): 39 of 20 000 such models for K in [1e7, 1e8), none below 4e6. The
/// package's own snap of rule 6 (`integerSnap`, relative, at most the integrality
/// tolerance) cuts none of them below 1e10. HiGHS 1.16.1 answers 60242702 on this model
/// with and without its presolve.
@Suite struct BoundTighteningRoundingFindingTests {
    static let k = 60_242_702.0
    static let a = 10.170741928084277
    static let yl = 0.0006026648185619293
    static let ru = 612712975.0930892

    static func model() -> CompiledLP {
        CompiledLP(
            a: SparseCSC.fromTriplets(rows: 1, cols: 2, [(0, 0, a), (0, 1, 1.0)]), c: [-1, 0],
            sense: .maximize, xl: [0, yl], xu: [1e9, 10], rl: [-.infinity], ru: [ru], integerColumns: [0])
    }

    @Test func theRoundingOfM1DoesNotCutOffAnIntegerPoint() {
        let lp = Self.model()
        // The point (K, yl) satisfies the model as given (exactly so in rationals).
        let violation = lp.maxViolation(at: [Self.k, Self.yl])
        #expect(violation.bounds == 0 && violation.rows <= 1e-6)
        let rules = Presolve.Options.Rules.all.union(.boundTightening)
        let pre = Presolve.run(lp, mode: .boundsOnly, options: .init(rules: rules))
        #expect(pre.outcome == .reduced)
        // The finding: the bound the presolve leaves must not be below K.
        #expect(pre.reduced.xu[0] >= Self.k, "the presolve leaves x ≤ \(pre.reduced.xu[0]), which cuts off x = \(Self.k)")
        print("PRE-21 rounding finding: x's upper bound after the presolve \(pre.reduced.xu[0]), K \(Self.k), row violation at (K, yl) \(violation.rows)")
    }
}
