// How the search reads a side of a row of integer columns (repair of 2026-12-24 of the finding
// `WholeRowsRepairFindingTests/aSideThatWasComputedAtALargerSizeKeepsItsPoints` and of specification v0.2 §13.17,
// item 62 (l)): the whole multiple of the row's step next beyond the side counts as on it where it lies within 1e-6 ·
// min(1, largest coefficient) of the side or within two units in the last place, and never from half a step on. The
// same table and the same family stand in `SideReadingHiGHSTests` (CP-SAT), `SideReadingPresolveTests` (rule M3) and
// `OneSideReadingTests` (`Automatic()`, and the three beside each other).

import Testing
import ZTronLPCore
import ZTronLPSimplex
import ZTronLPTestSupport
@testable import ZTronLPBranchAndBound

/// max z over whole z in 0…9 under `coefficient · z ≤ side`, and what HiGHS 1.16.1 answers (default options; `p1` to
/// `p10` and `p3b` of `verification/implementation/handoff/run-2026-12-23/whole-rows`, run again on 2026-12-24).
struct SideOfHiGHS: Sendable, CustomTestStringConvertible {
    var coefficient: Double
    var side: Double
    var highs: Double
    var testDescription: String { "\(coefficient) z <= \(side)" }

    static let table = [
        SideOfHiGHS(coefficient: 1, side: 3.9999995, highs: 4), SideOfHiGHS(coefficient: 1, side: 3.999998, highs: 3),
        SideOfHiGHS(coefficient: 1, side: 3.99999, highs: 3), SideOfHiGHS(coefficient: 1000, side: 3999.9999995, highs: 4),
        SideOfHiGHS(coefficient: 1000, side: 3999.99992, highs: 3), SideOfHiGHS(coefficient: 1e6, side: 3_999_999.5, highs: 3),
        SideOfHiGHS(coefficient: 37.3, side: 149.199999, highs: 4), SideOfHiGHS(coefficient: 37.3, side: 149.19999, highs: 3),
        SideOfHiGHS(coefficient: 50_000_005, side: 200_000_019.9999995, highs: 4),
        SideOfHiGHS(coefficient: 50_000_005, side: 200_000_019.99999, highs: 3),
        SideOfHiGHS(coefficient: 50_000_005, side: 200_000_019, highs: 3),
    ]
}

/// The four ways through the search that the reading must not depend on, with rule M3 of the presolve and without.
struct ReadingWay: Sendable, CustomTestStringConvertible {
    var method: Simplex.Method
    var presolve: MILPPresolve
    var hasM3: Bool
    var testDescription: String { "\(method), \(presolve), M3 \(hasM3 ? "on" : "off")" }

    static let all = [Simplex.Method.primal, .dual].flatMap { method in
        [MILPPresolve.boundsOnly, .reduce].flatMap { presolve in
            [true, false].map { ReadingWay(method: method, presolve: presolve, hasM3: $0) }
        }
    }

    func solve(_ lp: CompiledLP, nodeLimit: Int = 400) async throws -> BranchAndBoundAnalysis<SimplexAnalysis> {
        var context = SolveContext()
        context.threads = 1
        context.timeLimit = 20
        return try await BranchAndBound(
            engine: Simplex(method), presolve: presolve, nodeLimit: nodeLimit, deterministic: true,
            presolveRules: hasM3 ? .all : Presolve.Options.Rules.all.subtracting(.integerRows)
        ).solve(lp, context: context)
    }
}

@Suite struct SideReadingSearchTests {
    // MARK: The table of HiGHS

    @Test(arguments: ReadingWay.all)
    func theSearchReadsASideAsHiGHSDoes(_ way: ReadingWay) async throws {
        for entry in SideOfHiGHS.table {
            // The side as an upper one, and as the lower one of the same row with its signs turned.
            for sign in [1.0, -1] {
                let lp = denseMIP(
                    c: [1], rows: [[sign * entry.coefficient]], rl: [sign > 0 ? -.infinity : -entry.side],
                    ru: [sign > 0 ? entry.side : .infinity], xu: [9], integer: [0], sense: .maximize)
                let answer = try await way.solve(lp)
                print("SIDE-READING search \(entry.testDescription) (\(way), \(sign > 0 ? "<=" : ">=")): \(answer.status) \(answer.objectiveValue ?? .nan), HiGHS \(entry.highs)")
                #expect(
                    answer.status == .optimal && answer.objectiveValue == entry.highs,
                    "\(entry.testDescription), \(sign > 0 ? "<=" : ">="): \(answer.status) \(answer.objectiveValue ?? .nan)")
            }
            // Over two columns, where no rule of the presolve makes a bound of a column of the row, and as an equation, which
            // has a point where 4 is read and none where 3 is.
            for lower in [-Double.infinity, entry.side] {
                let lp = denseMIP(
                    c: [1, 2], rows: [[entry.coefficient, entry.coefficient]], rl: [lower], ru: [entry.side], xu: [9, 9],
                    integer: [0, 1], sense: .maximize)
                let answer = try await way.solve(lp)
                let isEmpty = lower.isFinite && entry.highs == 3
                #expect(
                    isEmpty ? answer.status == .infeasible : answer.status == .optimal && answer.objectiveValue == 2 * entry.highs,
                    "\(entry.testDescription), two columns from \(lower): \(answer.status) \(answer.objectiveValue ?? .nan)")
            }
        }
    }

    // MARK: A computed side at every size

    /// Shares of 10⁴ steps of 10³ to 10¹³, the side as a double multiplies: `0.57 * 1e11` is one unit in the last place
    /// below 5.7·10¹⁰. The optimum of max x + y is the share, whichever side of it the product falls on, and it is
    /// found at once: before the repair the search walked the 5,701 points of the face one after another from sides of 2³³ on.
    @Test(arguments: ReadingWay.all)
    func aComputedSideKeepsItsPointsAtEverySize(_ way: ReadingWay) async throws {
        var below = 0
        for power in 3...13 {
            let weight = (0..<power).reduce(1.0) { value, _ in value * 10 }
            for share in [0.57, 0.29, 0.07, 0.35] {
                let side = share * (weight * 1e4)
                let steps = (share * 1e4).rounded()
                if side < steps * weight { below += 1 }
                for lower in [-Double.infinity, side] {
                    let lp = denseMIP(
                        c: [1, 1], rows: [[weight, weight]], rl: [lower], ru: [side], xu: [10_000, 10_000], integer: [0, 1],
                        sense: .maximize)
                    let answer = try await way.solve(lp, nodeLimit: 60)
                    #expect(
                        answer.status == .optimal && answer.objectiveValue == steps,
                        "\(share) of 1e\(power + 4), from \(lower): \(answer.status) \(answer.objectiveValue ?? .nan), \(answer.nodesProcessed) nodes")
                }
            }
        }
        #expect(below >= 5, "the premise: \(below) sides below their activity")
        // Steps of 1 in sides of 10¹⁰ to 10¹⁴, where a unit in the last place is up to a hundredth: the equation has its points.
        for power in 10...14 {
            let all = (0..<power).reduce(1.0) { value, _ in value * 10 }
            for share in [0.57, 0.29, 0.07, 0.35] {
                let side = share * all
                let lp = denseMIP(
                    c: [1, 0], rows: [[1, 1]], rl: [side], ru: [side], xu: [all, 3], integer: [0, 1], sense: .maximize)
                let answer = try await way.solve(lp, nodeLimit: 60)
                #expect(
                    answer.status == .optimal && answer.objectiveValue == (share * 100).rounded() * (all / 100),
                    "x + y = \(side): \(answer.status) \(answer.objectiveValue ?? .nan)")
            }
        }
    }

    // MARK: What is not read further out

    /// The other side of the guard. A side that is a whole number of units short of an activity, by more than two units in
    /// its last place, is no computed one, and one on a whole multiple of the step stays where it is, whatever the size:
    /// the optimum is the next activity inside.
    @Test(arguments: ReadingWay.all)
    func aSideShortOfAnActivityByMoreThanItsRoundingLosesIt(_ way: ReadingWay) async throws {
        for (weight, short) in [(1.0, 1e-5), (1e3, 1e-5), (1e7, 1e-3), (1e7, 1), (1e9, 1), (1e11, 5), (0.1, 1e-6), (37.3, 3e-6), (0.25, 1e-6)] {
            let side = weight * 5_700 - short
            #expect(side < weight * 5_700, "the premise")
            // One column apart from the other: the face of the relaxation has one point, not 5,701.
            let lp = denseMIP(
                c: [1, 0], rows: [[weight, weight]], rl: [-.infinity], ru: [side], xu: [10_000, 3], integer: [0, 1], sense: .maximize)
            let answer = try await way.solve(lp)
            #expect(
                answer.status == .optimal && answer.objectiveValue == 5_699,
                "\(weight), short by \(short): \(answer.status) \(answer.objectiveValue ?? .nan)")
        }
        // On a multiple of the step: itself.
        for power in 0...14 {
            let weight = (0..<power).reduce(1.0) { value, _ in value * 10 }
            let lp = denseMIP(
                c: [1, 0], rows: [[weight, weight]], rl: [-.infinity], ru: [weight * 13], xu: [100, 3], integer: [0, 1], sense: .maximize)
            let answer = try await way.solve(lp)
            #expect(answer.status == .optimal && answer.objectiveValue == 13, "13 steps of 1e\(power): \(answer.objectiveValue ?? .nan)")
        }
    }

    /// A run that asks for a tighter row than the default: 5 − 2e-7 is read as 5 by default, and is no 5 where the run's
    /// tolerance is 1e-8 or 1e-9. A side short of 5 by five times the run's tolerance is, as 5 − 5e-7 is by default: ten times
    /// the tolerance is what a side forgives.
    @Test(arguments: [Simplex.Method.primal, .dual], [1e-8, 1e-9])
    func aStricterRunReadsASideStrictly(_ method: Simplex.Method, _ tolerance: Double) async throws {
        for (short, highest) in [(2e-7, 4.0), (5 * tolerance, 5)] {
            let lp = denseMIP(
                c: [1, 2], rows: [[1, 1]], rl: [-.infinity], ru: [5 - short], xu: [9, 9], integer: [0, 1], sense: .maximize)
            var context = SolveContext()
            context.threads = 1
            context.timeLimit = 20
            var tight = Tolerances.default
            tight.primalFeasibility = tolerance
            let answer = try await BranchAndBound(engine: Simplex(method, tolerances: tight), deterministic: true)
                .solve(lp, context: context)
            #expect(
                answer.status == .optimal && answer.objectiveValue == 2 * highest,
                "5 - \(short) within \(tolerance): \(answer.status) \(answer.objectiveValue ?? .nan)")
        }
    }

    // MARK: A seeded family

    /// 240 models with one or two rows of two or three integer columns in 0…3, steps from 0.01 to 10⁹, sides beside a
    /// multiple of the step by up to three allowances, on it, or between two: the answer is the best point of the
    /// reading, found by listing them, in each of the eight ways.
    @Test(arguments: ReadingWay.all)
    func onSeededSidesTheSearchFindsTheBestPointOfTheReading(_ way: ReadingWay) async throws {
        var wrong: [String] = []
        for index in 0..<240 {
            let model = SeededSides(index)
            let answer = try await way.solve(model.lp, nodeLimit: 4_000)
            let expected = model.best
            let isRight = expected.map { answer.status == .optimal && answer.objectiveValue == Double($0) } ?? (answer.status == .infeasible)
            if !isRight {
                wrong.append("\(index): \(answer.status) \(answer.objectiveValue ?? .nan), listed \(expected.map { "\($0)" } ?? "none"); \(model)")
            }
        }
        print("SIDE-READING seeded (\(way)): \(wrong.count) of 240 wrong")
        #expect(wrong.isEmpty, "\(wrong.count) of 240: \(wrong.prefix(3))")
    }
}

/// A model of the family of sides beside a multiple of their row's step. The rows are kept as whole numbers of steps, so
/// that the listing knows every activity exactly.
struct SeededSides: CustomStringConvertible {
    var rows: [(step: Double, counts: [Int], lower: Double, upper: Double)] = []
    var cost: [Int] = []

    init(_ index: Int) {
        var rng = SeededGenerator(seed: 0x51DE_2412 + UInt64(index))
        let n = rng.integer(in: 2...3)
        cost = (0..<n).map { _ in rng.integer(in: 1...9) }
        for _ in 0..<rng.integer(in: 1...2) {
            // A number of a decimal power below, 1 for whole steps: the step is their quotient, as a reader rounds it.
            let (whole, scale) = Self.steps[rng.integer(in: 0...(Self.steps.count - 1))]
            var counts = (0..<n).map { _ in rng.integer(in: 1...5) * (rng.chance(0.2) ? -1 : 1) }
            // One coefficient is the step itself, so that no larger number divides the row.
            counts[rng.integer(in: 0...(n - 1))] = 1
            let at = (0..<n).map { _ in rng.integer(in: 0...3) }
            let steps = zip(counts, at).reduce(0) { $0 + $1.0 * $1.1 }
            let activity = Double(steps) * whole / scale
            let step = whole / scale
            let allowed = Self.reading(at: activity, step: step, largest: Double(counts.map(abs).max()!) * step)
            let side: Double
            switch rng.integer(in: 0...5) {
            case 0: side = activity
            case 1: side = activity + (rng.chance(0.5) ? 0.3 : -0.3) * step
            case 2: side = rng.chance(0.5) ? activity.nextUp : activity.nextDown
            default: side = activity + allowed * [0.2, 0.8, 1.4, 3, -0.2, -0.8, -1.4, -3][rng.integer(in: 0...7)]
            }
            let kind = rng.integer(in: 0...4)
            rows.append((step, counts, kind < 2 ? -.infinity : side, kind == 2 || kind == 3 ? .infinity : side))
            wholes.append((whole, scale))
        }
    }

    private static let steps: [(Double, Double)] = [
        (1, 1), (7, 1), (100, 1), (50_000_005, 1), (1e7, 1), (1e9, 1), (1, 10), (3, 100), (373, 10), (1, 4),
    ]
    private var wholes: [(whole: Double, scale: Double)] = []

    /// The reading, written again.
    static func reading(at activity: Double, step: Double, largest: Double) -> Double {
        let size = abs(activity)
        let millionth = min(1e-6, 0.99999e-6 * max(1, size - 1)) * min(1, largest)
        return min(max(millionth, 2 * Double.ulpOfOne * size), 0.49 * step)
    }

    var lp: CompiledLP {
        denseMIP(
            c: cost.map(Double.init),
            rows: zip(rows, wholes).map { row, number in row.counts.map { Double($0) * number.whole / number.scale } },
            rl: rows.map { $0.lower }, ru: rows.map { $0.upper }, xu: cost.map { _ in 3 }, integer: Array(cost.indices), sense: .maximize)
    }

    /// The best objective over the points whose every activity is within the reading of the sides.
    var best: Int? {
        var best: Int?
        for code in 0..<(cost.reduce(1) { all, _ in all * 4 }) {
            var rest = code
            let point = cost.map { _ -> Int in defer { rest /= 4 }; return rest % 4 }
            let isIn = zip(rows, wholes).allSatisfy { row, number in
                let activity = Double(zip(row.counts, point).reduce(0) { $0 + $1.0 * $1.1 }) * number.whole / number.scale
                let largest = Double(row.counts.map(abs).max()!) * row.step
                let allowed = Self.reading(at: activity, step: row.step, largest: largest)
                return activity - row.upper <= allowed && row.lower - activity <= allowed
            }
            if isIn { best = max(best ?? .min, zip(cost, point).reduce(0) { $0 + $1.0 * $1.1 }) }
        }
        return best
    }

    var description: String {
        "max \(cost) under " + rows.map { "\($0.lower) <= \($0.step) * \($0.counts) <= \($0.upper)" }.joined(separator: ", ")
    }
}
