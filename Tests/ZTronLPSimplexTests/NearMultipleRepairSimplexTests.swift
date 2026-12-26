// What the repair of finding C of the closing review of group PRE-15 (rule P6, free column
// singletons) does to the answers of the simplex on the planted copies of columns of rule P8
// (2026-12-24, with Opus 5.6). The repair itself is tested in the core target
// (`RoundedCostRepairTests`). The pass's repair of finding B is not in the package (§13.17
// item 104): what it left is the second test of `RepairPRE15SimplexFindingTests` below.

import Testing
import ZTronLPNumerics
import ZTronLPTestSupport
@testable import ZTronLPCore
@testable import ZTronLPSimplex

private let delta = 9e-11

@Suite struct NearMultipleRepairSimplexTests {
    /// The planted instance `seed` of the PRE-15 tests, six copies of columns with it; on two seeds
    /// of three every entry of a copy is moved by up to 4.5e-11 of itself, so that the copies are
    /// near multiples and no more.
    static func family(_ seed: UInt64) -> (lp: CompiledLP, objective: Double) {
        var options = ConstructedOptions()
        options.degenerate = seed % 5 == 1
        options.freeColumns = seed % 5 == 2
        options.rangeRows = seed % 5 == 3
        options.maximize = seed % 5 == 4
        let base = InstanceGenerator.constructedOptimum(
            rows: 8 + Int(seed % 9), columns: 20 + Int(seed % 13), seed: 7_000 + seed, options: options)
        let planted = InstanceGenerator.planted(base, columns: 6, seed: seed, kinds: [.duplicateProportional, .duplicateDominated])
        guard seed % 3 != 0 else { return (planted.lp, planted.objective) }
        var rng = SeededGenerator(seed: 90_000 + seed)
        let lp = planted.lp
        var values = lp.a.values
        for column in planted.plantedColumns {
            for p in lp.a.range(ofColumn: column.index) { values[p] *= 1 + rng.uniform(in: -4.5e-11...4.5e-11) }
        }
        let a = SparseCSC(rows: Int32(lp.m), cols: Int32(lp.n), colStart: lp.a.colStart, rowIndex: lp.a.rowIndex, values: values)
        return (
            CompiledLP(
                a: a, c: lp.c, c0: lp.c0, sense: lp.sense, xl: lp.xl, xu: lp.xu, rl: lp.rl, ru: lp.ru, integerColumns: [],
                names: nil), planted.objective)
    }

    /// How many reduced costs of an answer, beyond 1e-7 and the rounding of their own sum, name a
    /// bound that the column is not on (minimization form).
    static func costsOnNoBound(_ lp: CompiledLP, x: [Double], y given: [Double]) -> Int {
        guard x.count == lp.n, given.count == lp.m else { return lp.n }
        let y = given.map { lp.sense == .maximize ? -$0 : $0 }
        return (0..<lp.n).filter { j in
            var cost = lp.c[j]
            var terms = Swift.abs(cost)
            for p in lp.a.range(ofColumn: j) {
                let part = lp.a.values[p] * y[Int(lp.a.rowIndex[p])]
                cost -= part
                terms += Swift.abs(part)
            }
            guard Swift.abs(cost) > Swift.max(1e-7, 64 * terms.ulp) else { return false }
            let bound = cost > 0 ? lp.xl[j] : lp.xu[j]
            return !(bound.isFinite && Swift.abs(x[j] - bound) <= 1e-9 * Swift.max(1, Swift.abs(bound)))
        }.count
    }

    /// Healthy input: 1,000 planted LPs with duplicated and nearly duplicated columns. Every one is
    /// answered with the planted optimum and a reduced cost of the right sign on every column, in
    /// one solve, and the rule fires as often as before the repair, 6,470 times. Before it seeds 29
    /// and 307 were solved twice, for a column that presolve recorded as improving forever.
    ///
    /// Read again on 2026-12-25 (§13.17 item 106): the 6,470 are the firings behind the reading
    /// `.acceptedInsideRange`, which options that name no reading were until then. By the default
    /// the rule leaves the nearly duplicated columns to the engine and fires 2,842 times, on the
    /// copies that are multiples as written. Both are asked, the default first, and what the first
    /// paragraph says holds for each.
    @Test func theCopiesOfColumnsAreTakenAndTheOptimaStay() async throws {
        let ways: [(reading: Presolve.Options.NearDuplicateColumns?, fired: Int)] = [(nil, 2842), (.acceptedInsideRange, 6470)]
        for (reading, fired) in ways {
            var strategy = Simplex()
            if let reading { strategy.presolveOptions.nearDuplicateColumns = reading }
            let name = reading.map { "\($0)" } ?? "the default"
            var taken = 0
            var twice: [UInt64] = []
            for seed in UInt64(0)..<1000 {
                let (lp, objective) = Self.family(seed)
                taken += Presolve.run(lp, options: strategy.presolveOptions).statistics.fired(.duplicateColumns)
                let answer = try await strategy.solve(lp)
                #expect(answer.status == .optimal, "\(name), seed \(seed): \(answer.status)")
                let off = Swift.abs((answer.objectiveValue ?? .nan) - objective) / (1 + Swift.abs(objective))
                #expect(off <= 1e-6, "\(name), seed \(seed): \(String(describing: answer.objectiveValue)) for \(objective)")
                #expect(Self.costsOnNoBound(lp, x: answer.primal ?? [], y: answer.dual ?? []) == 0, "\(name), seed \(seed)")
                if answer.postsolveRepairs > 0 || answer.warnings.contains(Simplex.refusedPresolveRay) { twice.append(seed) }
            }
            #expect(taken == fired, "\(name): \(taken)")
            #expect(twice.isEmpty, "\(name): \(twice)")
        }
    }

    static let threeNearMultiples = denseLP(
        c: [0, 1, 1, 1, 0],
        rows: [[1, 1, 1, 1, -1], [1, 1 + delta, 1 + delta, 1 + delta, -1], [0, 0, 0, 0, 1]],
        rl: [0, 3300 * delta, 3300], ru: [0, 3300 * delta, 3300], xl: [0, 0, 0, 0, -inf], xu: [inf, 1100, 1100, 1100, inf])
}

/// Met beside the repair, 2026-12-24; not repaired (bare failing tests, red on purpose).
@Suite struct RepairPRE15SimplexFindingTests {
    /// Finding B of the closing review of group PRE-15 through the engine, by the measure of an
    /// answer and not of one column (written by the session at the audit of the repair pass,
    /// 2026-12-24). The model of
    /// `ReviewPRE15GroupFindingTests.aNearMultipleFixedThroughTheRangeKeepsTheSignOfItsReducedCost`:
    /// the answer is ".optimal" at the presolve's point (1, 0, 1), and the reduced cost of the
    /// near multiple, −9.0e-7 and −9.0e-3, names its upper bound, 10, while the column is at 0.
    /// The pass's repair moved the duals as a pivot of the two columns would and left the point:
    /// the fixed column's reduced cost was then 0 and its twin's 9.0e-7 and 9.0e-3, which name the
    /// lower bound, 0, of a column that is at 1. One reduced cost names a bound that its column
    /// is not on before that repair and with it, which is why it is not in the package. HiGHS
    /// 1.16.1 answers at (0, 0.99999999991, 1.00000000009) with the duals of the pivot. What
    /// should hold: no reduced cost of an optimal answer, beyond 1e-7 and the rounding of its
    /// own sum, names a bound that the column is not on.
    @Test(arguments: [-1e4, -1e8], [Simplex.Method.dual, .primal])
    func noReducedCostOfTheAnswerNamesABoundThatItsColumnIsNotOn(_ costOfM: Double, _ method: Simplex.Method) async throws {
        let lp = denseLP(
            c: [1, 1 + 1e-9, costOfM], rows: [[1, 1, 1], [1, 1 + delta, 0]], rl: [2, 1], ru: [2, 1], xl: [0, 0, 0],
            xu: [inf, 10, inf])
        let answer = try await Simplex(method).solve(lp)
        #expect(answer.status == .optimal, "\(answer.status)")
        let x = try #require(answer.primal), y = try #require(answer.dual)
        let named = NearMultipleRepairSimplexTests.costsOnNoBound(lp, x: x, y: y)
        #expect(named == 0, "\(named) reduced cost(s) of \(String(describing: answer.reducedCosts)) at \(x)")
    }

    /// The model of finding A has the point (0, 1100, 1100, 1100, 3300), which holds every row
    /// exactly, and its optimum is 3300 (2189 for points that miss row 1 by up to 1e-7). Neither
    /// method answers: "infeasibility was concluded, but no dual ray proves it", with presolve and
    /// without, before the repair as after. (HiGHS 1.16.1 without presolve: "optimal" 0, at a
    /// point that misses rows 0 and 1 by 2.97e-7, with a warning; with presolve "infeasible".) What
    /// should hold: an answer for a problem that has a point.
    @Test(arguments: [Simplex.Method.dual, .primal])
    func aProblemWhosePointNeedsAllOfThreeNearMultiplesIsAnswered(_ method: Simplex.Method) async throws {
        let lp = NearMultipleRepairSimplexTests.threeNearMultiples
        let miss = lp.maxViolation(at: [0, 1100, 1100, 1100, 3300])
        #expect(miss.rows <= 1e-12)
        let answer = try await Simplex(method, presolve: false).solve(lp)
        #expect(answer.status == .optimal, "\(answer.status)")
    }
}
