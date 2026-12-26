import Testing
@testable import ZTronLPBranchAndBound
@testable import ZTronLPCPSAT
import ZTronLPOptimizer
import ZTronLPTestSupport

// One reading of a side in three places: the search (`IncumbentRule.admits`, `IntegerRow.reading`), CP-SAT
// (`CPModel.wholeSide`) and rule M3 of the presolve (`integerRows()`); and the default strategy, whose members are the first
// two behind the third (repair of 2026-12-24, specification v0.2 §13.17 item 62 (l)). This target sees all of them.

private let inf = Double.infinity

/// max cost·x over integer columns in 0…high with one row between two sides.
private func model(_ row: [Double], _ lower: Double, _ upper: Double, cost: [Double], high: Double) -> CompiledLP {
    CompiledLP(
        a: SparseCSC.fromTriplets(rows: 1, cols: row.count, row.indices.map { (row: 0, col: $0, value: row[$0]) }),
        c: cost.map { -$0 }, sense: .maximize, xl: row.map { _ in 0 }, xu: row.map { _ in high }, rl: [lower], ru: [upper],
        integerColumns: row.indices.map { Int32($0) })
}

private func context(threads: Int, timeLimit: Double = 20) -> SolveContext {
    var context = SolveContext()
    context.threads = threads
    context.timeLimit = timeLimit
    return context
}

@Suite(.serialized) struct OneSideReadingTests {
    /// Coefficient, side, and the best z that HiGHS 1.16.1 answers for max z over 0…9.
    static let table: [(coefficient: Double, side: Double, highs: Double)] = [
        (1, 3.9999995, 4), (1, 3.999998, 3), (1, 3.99999, 3), (1000, 3999.9999995, 4), (1000, 3999.99992, 3),
        (1e6, 3_999_999.5, 3), (37.3, 149.199999, 4), (37.3, 149.19999, 3), (50_000_005, 200_000_019.9999995, 4),
        (50_000_005, 200_000_019.99999, 3), (50_000_005, 200_000_019, 3),
    ]

    @Test(arguments: [1, 2])
    func theDefaultReadsASideAsHiGHSDoes(_ threads: Int) async throws {
        for (a, side, highs) in Self.table {
            for _ in 0..<(threads == 1 ? 1 : 10) {
                let upper = try await Automatic().solve(model([a], -inf, side, cost: [1], high: 9), context: context(threads: threads))
                print("SIDE-READING Automatic, \(threads) threads, \(a) z <= \(side): \(upper.status) \(upper.objectiveValue ?? .nan), HiGHS \(highs)")
                #expect(
                    upper.status == .optimal && upper.objectiveValue == highs,
                    "\(a) z <= \(side), \(upper.engine): \(upper.status) \(upper.objectiveValue ?? .nan)")
                let equation = try await Automatic().solve(model([a, a], side, side, cost: [1, 2], high: 9), context: context(threads: threads))
                #expect(
                    highs == 4 ? equation.objectiveValue == 8 : equation.status == .infeasible,
                    "\(a) (x + y) = \(side), \(equation.engine): \(equation.status) \(equation.objectiveValue ?? .nan)")
            }
        }
    }

    /// A side that a double multiplied, a unit in the last place beside its activity: one answer, the point on it, at sides
    /// of 5.7·10⁶ to 5.7·10¹⁷ and whichever member concludes first.
    @Test(arguments: [1, 2])
    func aComputedSideKeepsItsPointsForBothMembers(_ threads: Int) async throws {
        for power in [3, 6, 7, 8, 10, 12, 13, 14] {
            let weight = (0..<power).reduce(1.0) { value, _ in value * 10 }
            for share in [0.57, 0.29, 0.07] {
                for lower in [-inf, share * (weight * 1e4)] {
                    let lp = model([weight, weight], lower, share * (weight * 1e4), cost: [1, 1], high: 10_000)
                    for _ in 0..<(threads == 1 ? 1 : 4) {
                        let answer = try await Automatic().solve(lp, context: context(threads: threads, timeLimit: 4))
                        #expect(
                            answer.status == .optimal && answer.objectiveValue == (share * 1e4).rounded(),
                            "\(share) of 1e\(power + 4) from \(lower), \(answer.engine): \(answer.status) \(answer.objectiveValue ?? .nan)")
                    }
                }
            }
        }
    }

    /// (2⁴⁰ + 1) z ≤ 989560464999299968 over 0…10⁶ (finding A5-01 (d)): 900000 steps are 32 beyond the side, a quarter of the
    /// distance between two doubles there, and no double is nearer to them. The search has had 900000 all along, for its sum
    /// is the same double as the side; CP-SAT took the side as stored and had 899999 until 2026-12-24, so that the default
    /// had the one or the other by the member that ended first. HiGHS 1.16.1: 900000, with its presolve and without.
    @Test func theDoubleNearestToAMultipleIsReadAsItByBothMembers() async throws {
        let lp = model([1_099_511_627_777], -inf, 989_560_464_999_299_968, cost: [1], high: 1_000_000)
        let search = try await BranchAndBound(engine: Simplex(.primal)).solve(lp, context: context(threads: 1))
        let cpsat = try await CPSAT(deterministic: true).solve(lp, context: context(threads: 1))
        #expect(
            search.objectiveValue == 900_000 && cpsat.objectiveValue == 900_000,
            "\(search.status) \(search.objectiveValue ?? .nan), \(cpsat.status) \(cpsat.objectiveValue ?? .nan)")
        for threads in [1, 2, 2, 2] {
            let given = try await Automatic().solve(lp, context: context(threads: threads))
            #expect(given.objectiveValue == 900_000, "\(threads) threads, \(given.engine): \(given.status) \(given.objectiveValue ?? .nan)")
        }
    }

    /// Whether the multiple `count` of the step counts as on the upper side `side`, for each of the three, at the row
    /// step·(x + y): the point (count, 0) by the rule for incumbents, the row's right-hand side in CP-SAT, and for M3 whether
    /// the equation keeps its points. `whole / scale` is the step.
    private static func read(_ whole: Double, _ scale: Double, count: Double, side: Double) -> (search: Bool, cpsat: Bool, presolve: Bool) {
        let step = whole / scale
        let lp = model([step, step], side, side, cost: [0, 0], high: max(9, 2 * abs(count)))
        let point = count < 0 ? nil : [count, 0]
        let search = point.map { IncumbentRule.admits($0, on: lp, feasibility: Tolerances.default.primalFeasibility) } ?? false
        let cpsat = CPModel.wholeSide(side, scale: scale, largest: step, divisor: Int64(whole)) == Int64(count)
        let pre = Presolve.run(lp, mode: .boundsOnly, options: .init(rules: .integerRows))
        if case .infeasible = pre.outcome { return (search, cpsat, false) }
        return (search, cpsat, true)
    }

    /// The three places have one reading. Sides beside a multiple of the step, from below: at a share of the allowance, at
    /// units in the last place, and at shares of the step, for steps of 1/64 to 10¹⁰ and activities up to 9·10¹⁵. M3 looks
    /// only at steps that a double holds exactly. It never reads less than the two others, and may read more, as it always
    /// has: 1e-7 of the model's unit (a row that lost its largest coefficient to a fixed column had 1e-7 of that one's unit)
    /// and a billionth of a step; the row then stays as given, for the search to read. A row with decimals keeps in the search
    /// what its own sum rounds by, a few units in the last place more: not asked here.
    @Test func theThreePlacesReadASideAlike() {
        var (kept, lost) = (0, 0)
        var parted: [String] = []
        let steps: [(whole: Double, scale: Double)] = [
            (1, 1), (3, 1), (100, 1), (50_000_005, 1), (1e7, 1), (1e10, 1), (5, 10), (25, 100), (15_625, 1e6), (1, 10), (373, 10), (7, 100),
        ]
        for (whole, scale) in steps {
            let step = whole / scale
            for count in [1.0, 2, 3, 57, 5_700, 5.7e5, 5.7e7, 1e9, 5.7e11, 1e13, 5.7e14, 9e15] where count * whole < 9_007_199_254_740_992 {
                let activity = count * whole / scale
                let millionth = 1e-6 * min(1, step)
                var shorts = [0, activity.ulp, 2 * activity.ulp, 3 * activity.ulp, 5 * activity.ulp, 0.45 * step, 0.55 * step, 0.75 * step]
                shorts += [0.05, 0.15, 0.5, 0.9, 1.1, 1.5, 3, 20].map { $0 * millionth }
                for short in shorts {
                    let side = activity - short
                    // What the side as stored is short by; a difference of near doubles is exact.
                    let miss = activity - side
                    let allowed = SeededReading.reading(at: activity, step: step, largest: step)
                    guard abs(miss / allowed - 1) > 1e-3 else { continue }
                    let isOn = miss <= allowed
                    if scale > 1, !isOn, miss < allowed + 8 * Double.ulpOfOne * activity { continue }
                    if isOn { kept += 1 } else { lost += 1 }
                    let (search, cpsat, presolve) = Self.read(whole, scale, count: count, side: side)
                    let isExact = [1.0, 2, 4, 8, 16, 32, 64].contains { ($0 * step).rounded() == $0 * step }
                    // The equation holds at the multiple below too, where that is as near.
                    let inner = (count - 1) * whole / scale
                    let snap = max(1.1e-9 * step, 1.1e-7)
                    let isOnInner = side - inner <= max(snap, SeededReading.reading(at: inner, step: step, largest: step))
                    let isM3Right = !isExact || presolve == (isOn || isOnInner) || (presolve && miss <= snap)
                    if search != isOn || cpsat != isOn || !isM3Right {
                        parted.append("\(count) steps of \(step), short by \(miss) of \(allowed): search \(search), CP-SAT \(cpsat), M3 \(presolve)")
                    }
                }
            }
        }
        print("SIDE-READING three places: \(parted.count) of \(kept + lost) sides read otherwise")
        #expect(parted.isEmpty, "\(parted.count) of \(kept + lost): \(parted.prefix(6))")
        #expect(kept > 300 && lost > 300, "the premise: \(kept) on the side, \(lost) beyond it")
    }
}

/// Beside the repair, not repaired: a finding as a bare failing test.
@Suite(.serialized) struct SideReadingFindingTests {
    /// Low. A column's bound is still read within 1e-7, where a row's side has HiGHS's 1e-6 now: max z over whole z in
    /// 0…3.9999995 is 3 for all of the strategies, and 4 for HiGHS 1.16.1. The same side as a row, z ≤ 3.9999995, is 4.
    @Test func aBoundOfAColumnIsReadAsHiGHSReadsIt() async throws {
        let lp = CompiledLP(
            a: SparseCSC.fromTriplets(rows: 0, cols: 1, []), c: [-1], sense: .maximize, xl: [0], xu: [3.9999995], rl: [], ru: [],
            integerColumns: [0])
        let search = try await BranchAndBound(engine: Simplex(.primal)).solve(lp, context: context(threads: 1))
        let cpsat = try await CPSAT(deterministic: true).solve(lp, context: context(threads: 1))
        let given = try await Automatic().solve(lp, context: context(threads: 2))
        #expect(
            [search.objectiveValue, cpsat.objectiveValue, given.objectiveValue] == [4, 4, 4],
            "\(search.objectiveValue ?? .nan), \(cpsat.objectiveValue ?? .nan), \(given.objectiveValue ?? .nan)")
    }
}

/// The reading, written again.
private enum SeededReading {
    static func reading(at activity: Double, step: Double, largest: Double) -> Double {
        let size = abs(activity)
        let millionth = min(1e-6, 0.99999e-6 * max(1, size - 1)) * min(1, largest)
        return min(max(millionth, 2 * Double.ulpOfOne * size), 0.49 * step)
    }
}
