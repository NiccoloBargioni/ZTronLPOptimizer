import Testing
import ZTronLPCore

/// Review of PRE-11.5, finding F1 (medium). `expandedBasis` writes `.fixed` for the logical
/// of a P6 row on the argument "a row whose working bounds are equal was an equation there
/// (... no rule makes a range an equation)". A substitution rounds: the range
/// `1 ≤ z + t ≤ 1 + 2⁻⁵²` with z fixed at −3 becomes `fl(1 + 3) = 4 = fl(1 + 2⁻⁵² + 3)`, an
/// equation in the working bounds, and P6 takes t with it. The logical of a row that is a
/// range in the problem as given then comes back `.fixed`; the arms of `.relaxedRowSide` and
/// `.forcingRow` decide `.fixed` by `original.rl == original.ru`, which would give `.atLower`
/// here (the expanded point has the row at 1, its lower bound).
@Suite("PRE-11.5 review findings")
struct FreeSingletonRangeRowFindingTests {
    @Test func aRangeRowRoundedToAnEquationIsNotFixedInTheExpandedBasis() throws {
        let upper = 1 + Double.ulpOfOne  // 1 + 2⁻⁵²: a range, one unit wide
        let lp = denseLP(
            rows: [[1, 1]], rl: [1], ru: [upper], c: [0, 1], xl: [-3, -.infinity], xu: [-3, .infinity])
        let pre = Presolve.run(lp, options: .init(rules: [.fixedColumns, .freeColumnSingletons]))
        try #require(pre.outcome == .solved && pre.statistics.fired(.freeColumnSingletons) == 1)
        let x = pre.expandPrimal([])
        #expect(x == [-3, 4])
        let none = Basis(status: [], basic: [])
        for basis in [pre.expandBasis(none), pre.expandBasis(none, duals: [])] {
            // The column t basic, and the logical of a row with rl < ru nonbasic at a bound
            // it has: `.fixed` is no status of that row in the problem as given.
            #expect(basis.status[1] == .basic)
            #expect(basis.status[2] == .atLower, "\(basis.status)")
        }
    }
}
