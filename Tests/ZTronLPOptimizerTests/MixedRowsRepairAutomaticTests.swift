import Testing
import ZTronLPOptimizer
import ZTronLPTestSupport

// `Automatic()` on the family of the repair of 2026-12-24 for the finding "`.optimal` at a point whole units beyond a
// side of a row that has a continuous column" (`MixedRowsRepairTests` of the target ZTronLPBranchAndBoundTests, whose models
// these are: the two targets share no code, so the family is written out again here).

/// Three integer columns over 0…4 and one or two continuous ones over 0…`most` in one row of large whole
/// coefficients, with a side above, below or both. The objective is maximized. The optimum follows from the
/// enumeration of the integer columns: beside each of their points the rest is a problem in at most two columns with one
/// row, whose optimum has all but one of them at an end.
private struct MixedRowsModel: Sendable, CustomStringConvertible {
    var row: [Int]
    var weights: [Double]
    /// The upper bounds of the continuous columns; ∞ for none.
    var most: [Double]
    var lower: Double
    var upper: Double
    var cost: [Int]
    /// What a unit of each continuous column adds to the objective; not above 0 where it has no upper bound.
    var gains: [Double]

    var lp: CompiledLP {
        let coefficients = row.map(Double.init) + weights
        return CompiledLP(
            a: SparseCSC.fromTriplets(
                rows: 1, cols: coefficients.count, coefficients.indices.map { (row: 0, col: $0, value: coefficients[$0]) }),
            c: cost.map { -Double($0) } + gains.map { -$0 }, sense: .maximize, xl: [Double](repeating: 0, count: coefficients.count),
            xu: row.map { _ in 4 } + most, rl: [lower], ru: [upper], integerColumns: row.indices.map(Int32.init))
    }

    /// The best objective beside the whole values `x`, `nil` where no continuous values hold the row there.
    func best(at x: [Int]) -> Double? {
        // What the integer columns leave of the sides: whole numbers that a double holds.
        let activity = Double(zip(row, x).reduce(0) { $0 + $1.0 * $1.1 })
        let sides = [lower - activity, upper - activity]
        func ends(without skipped: Int?) -> [[Double]] {
            most.indices.reduce([[]]) { held, c in
                let values = c == skipped ? [0] : most[c].isFinite ? [0, most[c]] : [0]
                return held.flatMap { start in values.map { start + [$0] } }
            }
        }
        func sum(_ s: [Double]) -> Double { zip(weights, s).reduce(0) { $0 + $1.0 * $1.1 } }
        var candidates = ends(without: nil)
        for c in weights.indices {
            for others in ends(without: c) {
                for side in sides where side.isFinite {
                    var s = others
                    s[c] = (side - sum(others)) / weights[c]
                    if s[c] >= -1e-12, s[c] <= most[c] * (1 + 1e-12) { candidates.append(s) }
                }
            }
        }
        let own = Double(zip(cost, x).reduce(0) { $0 + $1.0 * $1.1 })
        // A value was solved for from the side: what it misses by is the rounding of the sum, large where it is 10¹⁵.
        func isHeld(_ s: [Double]) -> Bool {
            let allowed = 1e-9 + 8 * Double.ulpOfOne * zip(weights, s).reduce(0) { $0 + abs($1.0 * $1.1) }
            return sum(s) >= sides[0] - allowed && sum(s) <= sides[1] + allowed
        }
        return candidates.filter(isHeld)
            .map { own + zip(gains, $0).reduce(0) { $0 + $1.0 * $1.1 } }.max()
    }

    /// The largest objective, and the whole values it is at.
    func enumerated() -> (value: Double, at: [Int])? {
        var found: (value: Double, at: [Int])?
        for x in 0...4 { for y in 0...4 { for z in 0...4 {
            if let value = best(at: [x, y, z]), value > (found?.value ?? -.infinity) { found = (value, [x, y, z]) }
        } } }
        return found
    }

    /// Whether an answer is the optimum but for its proof: the search ended with a bound that is not within the gap.
    func isUnproven(status: SolveStatus, objective: Double?) -> Bool {
        guard status == .feasible(stoppedBy: .searchExhausted), let objective, let optimum = enumerated() else { return false }
        return abs(objective - optimum.value) <= 1e-6 * max(1, abs(optimum.value))
    }

    /// What is wrong with an answer; `nil` when nothing is. The default stops within its gap, one part in ten thousand.
    func fault(status: SolveStatus, objective: Double?, point: [Double]?) -> String? {
        guard let optimum = enumerated() else {
            return status == .infeasible ? nil : "\(status) \(objective ?? .nan) at \(point ?? []), and there is no point"
        }
        guard status == .optimal, let objective, let point else { return "\(status), the optimum is \(optimum)" }
        let off = objective - optimum.value
        if off > 1e-6 * max(1, abs(optimum.value)) || off < -1.01e-4 * max(1, abs(optimum.value)) {
            return "optimal \(objective) at \(point), the optimum is \(optimum)"
        }
        if best(at: point.prefix(3).map { Int($0.rounded()) }) == nil { return "no values complete \(point)" }
        return nil
    }

    var description: String {
        "maximize \(cost) + \(gains), \(lower) <= \(row) + \(weights) <= \(upper), s <= \(most)"
    }

    /// Model `index`: coefficients of 1e7 to 1e13, a side one to five units short of a point that the costs prefer, and
    /// continuous columns with ranges of 0.1 to 1e4, whose room in the row is half a unit more or less than what is
    /// short, or half a unit, or a hundred. A third of them have no upper bound. Three of five rows have a side above,
    /// one in five one below, one in five is an equation.
    static func seeded(_ index: Int) -> MixedRowsModel {
        var rng = SeededGenerator(seed: 0x3D19_7000 + UInt64(index))
        var size = 10_000_000
        for _ in 0..<rng.integer(in: 0...5) { size *= 10 }
        let row = (0..<3).map { _ in rng.integer(in: 1...9) * size + rng.integer(in: 1...9) }
        let cost = (0..<3).map { _ in rng.integer(in: 1...9) }
        let short = rng.integer(in: 1...5)
        let side = Double((0..<3).reduce(0) { $0 + row[$1] * rng.integer(in: 1...4) } - short)
        var (weights, most, gains): ([Double], [Double], [Double]) = ([], [], [])
        for _ in 0..<rng.integer(in: 1...2) {
            let capacity = [0.5, Double(short) - 0.5, Double(short) + 0.5, Double(short) + 1, 100.5][rng.integer(in: 0...4)]
            let range = [0.1, 1, 30, 1000, 10_000][rng.integer(in: 0...4)]
            let givesRoom = rng.chance(0.67)
            let hasEnd = !rng.chance(1.0 / 3)
            let worth = [0, 0.02, 0.5, 3][rng.integer(in: 0...3)] / range
            weights.append((givesRoom ? -1 : 1) * capacity / range)
            most.append(hasEnd ? range : .infinity)
            gains.append(givesRoom || !hasEnd ? -worth : worth)
        }
        switch rng.integer(in: 0...4) {
        case 0:
            return MixedRowsModel(
                row: row.map { -$0 }, weights: weights.map { -$0 }, most: most, lower: -side, upper: .infinity, cost: cost, gains: gains)
        case 1:
            return MixedRowsModel(row: row, weights: weights, most: most, lower: side, upper: side, cost: cost, gains: gains)
        default:
            return MixedRowsModel(row: row, weights: weights, most: most, lower: -.infinity, upper: side, cost: cost, gains: gains)
        }
    }
}

@Suite struct MixedRowsRepairAutomaticTests {
    /// 600 seeded models with one row of integer and continuous columns against their enumeration, by the default
    /// strategy. No answer is worth more than the optimum, by more than one part in a million. One that is the optimum
    /// without its proof is counted apart (`MixedRowsRepairFindingTests` of the branch-and-bound target).
    @Test(arguments: [1, 2])
    func onSeededRowsWithContinuousColumnsTheDefaultFindsTheEnumeratedOptimum(_ threads: Int) async throws {
        var (wrong, unproven): ([String], [Int]) = ([], [])
        for index in 0..<600 {
            let model = MixedRowsModel.seeded(index)
            var context = SolveContext()
            context.threads = threads
            context.timeLimit = 60
            let answer = try await Automatic().solve(model.lp, context: context)
            if model.isUnproven(status: answer.status, objective: answer.objectiveValue) {
                unproven.append(index)
            } else if let fault = model.fault(status: answer.status, objective: answer.objectiveValue, point: answer.primal) {
                wrong.append("\(index), by \(answer.engine): \(fault)")
            }
        }
        #expect(wrong.isEmpty, "\(wrong.count) of 600: \(wrong.prefix(4))")
        #expect(unproven.count <= 3, "\(unproven)")
    }
}
