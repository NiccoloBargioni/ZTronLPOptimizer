// The repair of the finding `aModelThatFallsForEverIsNotGivenABound` (specification v0.2 §4.1, §9.5): the root of a search
// whose relaxation is solved within the tolerances and falls for ever, by less for each unit than a solve takes for a fall.
// `Simplex.unlessItFallsForEver` is asked there without a floor. Target: ZTronLPBranchAndBoundTests.

import Testing
import ZTronLPCore
@testable import ZTronLPBranchAndBound
@testable import ZTronLPSimplex

@Suite struct ThinFallSearchRepairTests {
    static let inf = Double.infinity

    /// The loop of the finding: x1 = x2 = x3 = x4 = 1 + `entry`·x5, falling by 3·2⁻²⁶ for each unit of x1, or rising by it.
    static func loop(_ entry: Double, x5AtMost end: Double = inf, falls: Bool = true) -> CompiledLP {
        let q = falls ? 6.5 - 0x1p-26 : 6.5 + 0x1p-26
        let lp = denseMIP(
            c: [-19.5, q, q, q, 0],
            rows: [[1, 0, 0, -1, 0], [0, 1, 0, 0, -entry], [0, -1, 1, 0, 0], [0, 0, -1, 1, 0]], rl: [0, 1, 0, 0],
            ru: [0, 1, 0, 0], integer: [0, 1, 2, 3, 4])
        return lp.withColumnBounds(xl: lp.xl, xu: [inf, inf, inf, inf, end])
    }

    /// The defect: the loop is "unbounded" with a whole point and its ray, and without an objective or a bound.
    @Test(arguments: [1.0, 8, 16]) func theLoopIsUnboundedWithAPointAndARay(_ entry: Double) async throws {
        let lp = Self.loop(entry)
        let answer = try await BranchAndBound().solve(lp)
        #expect(answer.status == .unbounded, "\(answer.status), bound \(String(describing: answer.bound))")
        #expect(answer.objectiveValue == nil && (answer.bound ?? -Self.inf) == -Self.inf)
        let point = try #require(answer.primal)
        #expect(point.allSatisfy { $0 == $0.rounded() && $0 >= 0 } && lp.a.multiply(point) == [0, 1, 0, 0], "\(point)")
        let ray = try #require(answer.root.primalRay)
        #expect(lp.rayCheck(ray, tolerance: 0) == nil, "\(ray)")
    }

    /// The twin of `SearchRepair4Tests.withoutAProvedRayNothingIsCalledUnbounded`. That test asks for `.optimal` at entry 1, as
    /// HiGHS answers, and `ThinFallSearchFindingTests.aModelThatFallsForEverIsNotGivenABound` asks for no such answer there:
    /// one of the two is red whatever the search does. The numbers are against the first: the answer has the bound −4.5e-5,
    /// and a whole point that meets every row exactly has −2.9e-3. All the rest of that test is asked here as it stands: a loop that rises has its
    /// optimum, and one that ends at x1 = 10¹², by a row with the entry 10⁻¹², has no ray.
    @Test(arguments: [Simplex.Method.primal, .dual])
    func nothingIsCalledUnboundedWithoutARayThatHolds(_ method: Simplex.Method) async throws {
        let search = BranchAndBound(engine: Simplex(method), deterministic: true)
        for entry in [1.0, 3, 8, 16] {
            let rising = try await search.solve(Self.loop(entry, falls: false))
            #expect(rising.status == .optimal && rising.primal == [1, 1, 1, 1, 0], "\(entry): \(rising.status)")
            #expect(abs(rising.objectiveValue ?? Self.inf) < 1e-6, "\(entry)")
            let loop = Self.loop(entry)
            var entries = [(row: loop.m, col: 0, value: 1e-12)]
            for j in 0..<loop.n {
                for p in loop.a.colStart[j]..<loop.a.colStart[j + 1] {
                    entries.append((row: Int(loop.a.rowIndex[p]), col: j, value: loop.a.values[p]))
                }
            }
            let held = CompiledLP(
                a: SparseCSC.fromTriplets(rows: loop.m + 1, cols: loop.n, entries), c: loop.c, xl: loop.xl, xu: loop.xu,
                rl: loop.rl + [-Self.inf], ru: loop.ru + [1], integerColumns: loop.integerColumns)
            let answer = try await search.solve(held)
            #expect(answer.status != .unbounded && answer.status != .infeasibleOrUnbounded, "\(entry): \(answer.status)")
            #expect(answer.primal != nil, "\(entry): \(answer.status)")
        }
        let (lp, far) = (Self.loop(1), 1 + 0x1p16)
        let thin = try await search.solve(lp)
        #expect(thin.status == .unbounded, "\(thin.status)")
        #expect(lp.a.multiply([far, far, far, far, 0x1p16]) == [0, 1, 0, 0])
        #expect(lp.objective(at: [far, far, far, far, 0x1p16]) < -2.9e-3)
    }

    /// The relaxation of the loop with entry 1 falls by 4.5e-8 for each unit, which a solve takes for none, as HiGHS does:
    /// the search asks without that floor, and only where the bound of its root rests on how far out a column is read.
    @Test func aSolveKeepsTheAnswerThatTheSearchDoesNot() async throws {
        let relaxed = Self.loop(1).relaxed()
        for method in [Simplex.Method.dual, .primal] {
            let answer = try await Simplex(method).solve(relaxed)
            #expect(answer.status == .optimal && answer.objectiveValue == -3 * 0x1p-26, "\(answer.status)")
            let past = try await Simplex(method).unlessItFallsForEver(
                answer, on: relaxed, byMoreThan: 0, context: SolveContext(), started: 0, deadline: .none)
            #expect(past.status == .unbounded && past.primalRay == [1, 1, 1, 1, 1], "\(past.status)")
            #expect(past.warnings.last == Simplex.fallsForEverWarning(by: 3 * 0x1p-26))
        }
    }

    /// Healthy. Costs typed in tenths that cancel along a loop: 0.3 is stored as 2.8e-17 less than the sum of 0.1 and 0.2 as
    /// stored, so one of the two loops falls for ever by that for each unit, in the numbers as stored. That is a rounding,
    /// which no answer calls a fall: the search gives the optimum 1 and a bound that is one.
    @Test(arguments: [1.0, -1]) func costsThatCancelButForARoundingKeepTheirOptimum(_ sign: Double) async throws {
        let lp = denseMIP(
            c: [0.1 * sign, 0.2 * sign, -0.3 * sign, 1], rows: [[1, -1, 0, 0], [0, 1, -1, 0], [0, 0, 0, 1]], rl: [0, 0, 1],
            ru: [0, 0, Self.inf], integer: [0, 1, 2, 3])
        let answer = try await BranchAndBound().solve(lp)
        #expect(answer.status == .optimal && answer.objectiveValue == 1, "\(answer.status), \(String(describing: answer.objectiveValue))")
        #expect(abs((answer.bound ?? 0) - 1) <= 1e-9, "\(String(describing: answer.bound))")
    }

    /// Healthy. The loop with an end has an optimum, whatever the reduced cost says: the search gives it and a bound.
    @Test(arguments: [1.0, 1000, 0x1p20]) func aLoopThatEndsKeepsItsOptimum(_ end: Double) async throws {
        let lp = Self.loop(1, x5AtMost: end)
        let answer = try await BranchAndBound().solve(lp)
        #expect(answer.status == .optimal, "\(answer.status)")
        let (objective, bound) = (try #require(answer.objectiveValue), try #require(answer.bound))
        let optimum = -3 * 0x1p-26 * (1 + end)
        #expect(abs(objective - optimum) <= 1e-9 && bound <= optimum + 1e-9, "\(objective), \(bound), \(optimum)")
    }
}
