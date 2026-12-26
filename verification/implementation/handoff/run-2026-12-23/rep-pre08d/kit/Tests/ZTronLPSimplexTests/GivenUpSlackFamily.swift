// The seeded family of the finding that rule P3 gives up a slack of the size of rounding which other rows
// multiply (specification v0.2 §13.17 item 101). The same file, to the letter, is in ZTronLPCoreTests,
// ZTronLPSimplexTests and ZTronLPInteriorPointTests (GivenUpSlack…Tests.swift).

import Foundation
import ZTronLPCore
import ZTronLPNumerics
import ZTronLPTestSupport

/// `min −v` over `a·x + y ≤ b` with x ≥ x0 and b one to four units in the last place of a·x0 above it, and behind
/// it `v ≤ M·y` for an M from 1e10 to 1e16: y takes what the side leaves, and v is M times that. What the side
/// leaves is known exactly here, and with it the optimum of the doubles as they are stored.
struct GivenUpSlackModel {
    /// What is different in a model, by the bits of its number.
    struct Shape: OptionSet {
        let rawValue: Int
        /// `w ≤ m1·y` and `v ≤ m2·w` with m1·m2 = M in the place of `v ≤ M·y`.
        static let chain = Shape(rawValue: 1)
        /// Two columns and two rows of their own beside it, whose optimum is −11 and which a presolve leaves to an
        /// engine.
        static let beside = Shape(rawValue: 2)
        /// The first row is written with ≥.
        static let mirrored = Shape(rawValue: 4)
        /// The objective is maximized, with its sign turned.
        static let maximized = Shape(rawValue: 8)
        /// The cost of x leads up from its bound, so that no rule but P3 puts it there.
        static let pulled = Shape(rawValue: 16)
        /// The first row has a column more, which a row of its own holds at 0: rule P3 finds the first row forcing in
        /// its second pass, after the rules behind it have had their turn. The cost of x leads up then too, or
        /// rule P4 puts x on its bound in the first pass and leaves nothing to rule P3.
        static let late = Shape(rawValue: 32)
        /// The first row is an equation with a slack column. Rule P5 takes the column out where the row is late.
        static let equation = Shape(rawValue: 64)
        /// The first row has 1 more on its side, and twice that row is beside it with the side that counts. Rule P7
        /// merges the two where they are late.
        static let twice = Shape(rawValue: 128)
    }

    let lp: CompiledLP
    let shape: Shape
    /// In the minimization form.
    let optimum: Double
    /// What y takes of the side.
    let slack: Double
    /// M, by which the rows behind y multiply it.
    let multiplier: Double

    init(_ k: Int) {
        var shape = Shape(rawValue: k & 255)
        if shape.contains(.late) { shape.insert(.pulled) }
        var rng = SeededGenerator(seed: 90_000 + UInt64(k))
        let a = [0.1, 0.2, 0.3, 0.4, 0.6, 0.7, 0.8, 0.9][rng.integer(in: 0...7)]
        let x0 = Double(rng.integer(in: 100...5000))
        let product = a * x0
        let b = product + Double(rng.integer(in: 1...4)) * product.ulp
        // b − a·x0 without a rounding: the difference of the two doubles is exact, and so is what the product rounds.
        let slack = (b - product) - (-product).addingProduct(a, x0)
        let exponent = rng.uniform(in: 10...16)
        let multiplier = pow(10, exponent)
        let first = shape.contains(.chain) ? pow(10, exponent * rng.uniform(in: 0.25...0.75)) : multiplier

        let inf = Double.infinity
        var (c, xl, xu) = ([Double](), [Double](), [Double]())
        func column(_ cost: Double, _ lower: Double, _ upper: Double) -> Int {
            c.append(cost)
            xl.append(lower)
            xu.append(upper)
            return c.count - 1
        }
        var (rl, ru) = ([Double](), [Double]())
        var entries: [(row: Int, col: Int, value: Double)] = []
        func row(_ terms: [(column: Int, value: Double)], _ lower: Double, _ upper: Double) {
            entries += terms.map { (rl.count, $0.column, $0.value) }
            rl.append(lower)
            ru.append(upper)
        }
        let (x, y, v) = (column(shape.contains(.pulled) ? -1e-3 : 0, x0, 2 * x0), column(0, 0, 1), column(-1, 0, 1e6))
        var terms: [(column: Int, value: Double)] = [(x, a), (y, 1)]
        /// `factor` times `terms ≤ bound`, written as the shape says.
        func side(_ factor: Double, _ bound: Double) {
            let signed: Double = shape.contains(.mirrored) ? -factor : factor
            var written = terms.map { (column: $0.column, value: signed * $0.value) }
            if shape.contains(.equation) {
                written.append((signed < 0 ? column(0, -inf, 0) : column(0, 0, inf), 1))
                row(written, signed * bound, signed * bound)
            } else {
                row(written, signed < 0 ? signed * bound : -inf, signed < 0 ? inf : signed * bound)
            }
        }
        if shape.contains(.late) {
            let held = column(0, -1, 1)
            terms.append((held, 1))
            row([(held, 1)], 0, 0)
        }
        side(1, shape.contains(.twice) ? b + 1 : b)
        if shape.contains(.twice) { side(2, b) }
        if shape.contains(.chain) {
            let w = column(0, 0, 1e6)
            row([(y, first), (w, -1)], 0, inf)
            row([(v, -1), (w, multiplier / first)], 0, inf)
        } else {
            row([(y, multiplier), (v, -1)], 0, inf)
        }
        if shape.contains(.beside) {
            let (u, t) = (column(-3, 0, 3), column(-2, 0, 3))
            row([(u, 1), (t, 1)], -inf, 4)
            row([(u, 1), (t, 3)], -inf, 7)
        }
        self.lp = CompiledLP(
            a: SparseCSC.fromTriplets(rows: rl.count, cols: c.count, entries), c: c,
            sense: shape.contains(.maximized) ? .maximize : .minimize, xl: xl, xu: xu, rl: rl, ru: ru)
        self.shape = shape
        self.optimum = (shape.contains(.pulled) ? -1e-3 * x0 : 0) - Swift.min(1e6, multiplier * slack)
            - (shape.contains(.beside) ? 11 : 0)
        self.slack = slack
        self.multiplier = multiplier
    }

    /// How much worse than the optimum an answer with the point `x` is, relative to max(1, |optimum|);
    /// negative where a tolerance lets it be better.
    func loss(at x: [Double]?) -> Double {
        guard let x, x.count == lp.n else { return .infinity }
        return (lp.internalObjective(at: x) - optimum) / Swift.max(1, Swift.abs(optimum))
    }
}
