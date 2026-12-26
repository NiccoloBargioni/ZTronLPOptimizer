// Closing review of group PRE-16 (2026-12-14): what rule P8 costs on a problem whose
// columns are all multiples of one another (two rows, n columns), and that integer columns
// are left alone. A measurement: it prints and passes. Target: ZTronLPCoreTests. Debug
// build: read the growth with n, not the seconds.

import Testing
@testable import ZTronLPCore

@Suite struct ReviewPRE16GroupCostMeasurementTests {
    static let inf = Double.infinity

    /// n columns (j + 1)·(1, 2) in two rows, boxes [0, 1]; `proportional`: costs j + 1 (every
    /// pair merges), otherwise costs j + 1 + (j mod 7) (no pair has costs in the ratio; the
    /// columns have upper bounds, so the domination fixes none).
    static func family(_ n: Int, proportional: Bool) -> CompiledLP {
        var entries: [(Int, Int, Double)] = []
        var c: [Double] = []
        for j in 0..<n {
            entries.append((0, j, Double(j + 1)))
            entries.append((1, j, 2 * Double(j + 1)))
            c.append(Double(j + 1) + (proportional ? 0 : Double(j % 7)))
        }
        return CompiledLP(
            a: SparseCSC.fromTriplets(rows: 2, cols: n, entries), c: c, xl: [Double](repeating: 0, count: n),
            xu: [Double](repeating: 1, count: n), rl: [1, -inf], ru: [inf, Double(n * n)])
    }

    @Test func theRuleOnColumnsThatAreAllMultiplesOfOneAnother() {
        let clock = ContinuousClock()
        for proportional in [true, false] {
            for n in [500, 1000, 2000, 4000] {
                let lp = Self.family(n, proportional: proportional)
                var with = Presolve.run(lp)
                let withTime = clock.measure { with = Presolve.run(lp) }
                var without = Presolve.run(lp, options: .init(rules: Presolve.Options.Rules.all.subtracting(.duplicateColumns)))
                let withoutTime = clock.measure {
                    without = Presolve.run(lp, options: .init(rules: Presolve.Options.Rules.all.subtracting(.duplicateColumns)))
                }
                print(
                    "MEASURE cost, costs \(proportional ? "in ratio" : "not in ratio"), n = \(n): with P8 \(withTime) "
                        + "(\(with.reduced.n) columns left, \(with.statistics.fired(.duplicateColumns)) firings), without \(withoutTime) "
                        + "(\(without.reduced.n) columns left)")
            }
        }
    }

    /// Integer columns that are multiples of one another are neither merged nor fixed, in
    /// mode `.full`; in mode `.boundsOnly` (the root of the branch and bound) the rule does
    /// not run at all.
    @Test func integerColumnsAreLeftAlone() {
        let lp = CompiledLP(
            a: SparseCSC.fromTriplets(
                rows: 2, cols: 4, [(0, 0, 1), (0, 1, 1), (0, 2, 1), (0, 3, 1), (1, 0, 2), (1, 1, 2), (1, 2, -1), (1, 3, -1)]),
            c: [-3, -3, -1, -1], xl: [0, 0, 0, 0], xu: [2, 2, 0.8, 0.8], rl: [-Self.inf, 0.5], ru: [3.5, Self.inf],
            integerColumns: [0, 1])
        let full = Presolve.run(lp)
        print("MEASURE integers: full, columns kept \(full.columnOrigin), statistics \(full.statistics)")
        #expect(full.columnOrigin.contains(0) && full.columnOrigin.contains(1))
        #expect(full.reduced.integerColumns.count == 2)
        let bounds = Presolve.run(lp, mode: .boundsOnly)
        print("MEASURE integers: bounds only, columns kept \(bounds.columnOrigin.count), statistics \(bounds.statistics)")
        #expect(bounds.reduced.n == 4 && bounds.statistics.fired(.duplicateColumns) == 0)
        // Mixed: an integer column and a continuous one that are multiples of one another.
        let mixed = CompiledLP(
            a: SparseCSC.fromTriplets(rows: 2, cols: 2, [(0, 0, 1), (0, 1, 1), (1, 0, 2), (1, 1, 2)]), c: [1, 1],
            xl: [0, 0], xu: [3, 3], rl: [1.5, -Self.inf], ru: [Self.inf, 9], integerColumns: [0])
        let pre = Presolve.run(mixed)
        print("MEASURE integers: an integer and a continuous multiple: \(pre.outcome), columns kept \(pre.columnOrigin), statistics \(pre.statistics)")
        #expect(pre.statistics.fired(.duplicateColumns) == 0)
    }
}
