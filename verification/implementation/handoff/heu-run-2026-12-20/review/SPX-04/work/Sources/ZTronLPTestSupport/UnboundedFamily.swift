// Unbounded problems made from feasible ones, for the tests of "unbounded" claims
// (specification v0.2 §4.1, group STB-01): the same models at every caller of the simplex
// engine.

import ZTronLPCore

extension InstanceGenerator {
    /// A feasible model with a known optimum made unbounded: one more column, `z ≥ 0` with a
    /// cost of −1 in the minimization form, that enters only the rows bounded on one side and
    /// pushes away from that side (`+1` where the row has a lower bound alone, `−1` where it
    /// has an upper bound alone, nothing in a row with both or with none).
    ///
    /// From a feasible point of the model every `z ≥ 0` is feasible, so the last unit vector
    /// is an exact ray whatever the model, and the new problem is unbounded
    /// (`unbounded_of_appended_column`, `familyEntry_fits` in
    /// `verification/lean/RayCheck.lean`). `point` is the model's optimal point with `z = 0`:
    /// feasible as far as the generator's own arithmetic is.
    public static func unbounded(from instance: ConstructedInstance) -> (lp: CompiledLP, point: [Double]) {
        let lp = instance.lp
        var entries: [(row: Int, col: Int, value: Double)] = []
        for j in 0..<lp.n {
            for p in lp.a.colStart[j]..<lp.a.colStart[j + 1] {
                entries.append((Int(lp.a.rowIndex[p]), j, lp.a.values[p]))
            }
        }
        for i in 0..<lp.m {
            if lp.ru[i] == .infinity && lp.rl[i] > -.infinity { entries.append((i, lp.n, 1)) }
            if lp.rl[i] == -.infinity && lp.ru[i] < .infinity { entries.append((i, lp.n, -1)) }
        }
        let made = CompiledLP(
            a: SparseCSC.fromTriplets(rows: lp.m, cols: lp.n + 1, entries), c: lp.c + [-1], sense: lp.sense,
            xl: lp.xl + [0], xu: lp.xu + [.infinity], rl: lp.rl, ru: lp.ru)
        return (made, instance.primal + [0])
    }

    /// `count` unbounded models: the oracle-1 mix of `constructedSuite(count:seed:minSize:maxSize:)`
    /// (degenerate models, free columns, range rows, maximizations), each made unbounded by
    /// `unbounded(from:)` and each with a feasible point.
    public static func unboundedSuite(
        count: Int, seed: UInt64, maxSize: (rows: Int, columns: Int)
    ) -> [(lp: CompiledLP, point: [Double])] {
        constructedSuite(count: count, seed: seed, maxSize: maxSize).map { unbounded(from: $0) }
    }
}
