// Presolve's own "unbounded" goes through the ray check in the interior point too
// (specification v0.2 §4.1 as revised on 2026-12-12; repair B of group PRE-11). The models
// and their derivations are those of ZTronLPSimplexTests/PresolveRayCheckEngineTests.swift.
// The interior point returns no ray; what is tested is the status and the warning.

import Testing
import ZTronLPCore
import ZTronLPInteriorPoint
import ZTronLPSimplex
import ZTronLPTestSupport

@Suite struct PresolveRayCheckInteriorPointTests {
    static let inf = Double.infinity

    static func model(c: [Double], rows: [[Double]], rl: [Double], ru: [Double]) -> CompiledLP {
        var entries: [(row: Int, col: Int, value: Double)] = []
        for (i, row) in rows.enumerated() {
            for (j, value) in row.enumerated() where value != 0 { entries.append((i, j, value)) }
        }
        return CompiledLP(
            a: SparseCSC.fromTriplets(rows: rows.count, cols: c.count, entries), c: c,
            xl: [Double](repeating: 0, count: c.count), xu: [Double](repeating: inf, count: c.count), rl: rl, ru: ru)
    }

    /// A record whose ray passes (an empty column with a real cost, ray (1, 0); a slack
    /// beside the column, ray (1, 1)) is answered `unbounded` as before, without the warning.
    @Test(arguments: [InteriorPoint.Crossover.lite, .none])
    func aRecordWhoseRayPassesIsAnsweredUnbounded(_ crossover: InteriorPoint.Crossover) async throws {
        let models: [(name: String, lp: CompiledLP, ray: [Double])] = [
            ("an empty column", Self.model(c: [-1, 1], rows: [[0, 1]], rl: [1], ru: [1]), [1, 0]),
            ("a slack beside the column", Self.model(c: [-1, 0], rows: [[1, -1]], rl: [0], ru: [0]), [1, 1]),
        ]
        for (name, lp, ray) in models {
            let pre = Presolve.run(lp)
            #expect(pre.unboundedColumn == 0 && pre.unboundedColumnRay() == ray, "\(name)")
            #expect(lp.rayCheck(ray) == nil, "\(name)")
            let answer = try await InteriorPoint(crossover: crossover).solve(lp)
            #expect(answer.status == .unbounded, "\(name): \(answer.status)")
            #expect(!answer.warnings.contains(Simplex.refusedPresolveRay), "\(name): \(answer.warnings)")
        }
    }

    /// A record whose ray the check refuses (the thin falls: `min −c·x`, `−k·x + y = 0`,
    /// x, y ≥ 0; the ray (1, k) falls by c/k < 1e-7 for each unit of its largest entry): the
    /// answer is the one of the run without presolve, with the warning.
    @Test(arguments: [InteriorPoint.Crossover.lite, .none])
    func aRecordWhoseRayIsRefusedGetsTheAnswerOfTheRunWithoutPresolve(_ crossover: InteriorPoint.Crossover) async throws {
        for (c, k) in [(1e-5, 1e3), (1e-3, 1e5), (0.05, 1e6)] {
            let lp = Self.model(c: [-c, 0], rows: [[-k, 1]], rl: [0], ru: [0])
            let pre = Presolve.run(lp)
            #expect(pre.unboundedColumn == 0 && pre.unboundedColumnRay() == [1, k], "cost \(c), ratio \(k)")
            #expect(lp.rayCheck([1, k]) != nil, "cost \(c), ratio \(k): the check accepts the thin ray")
            let plain = try await InteriorPoint(crossover: crossover, presolve: false).solve(lp)
            let answer = try await InteriorPoint(crossover: crossover).solve(lp)
            #expect(answer.status == plain.status, "cost \(c), ratio \(k): \(answer.status), without presolve \(plain.status)")
            #expect(answer.warnings.contains(Simplex.refusedPresolveRay), "cost \(c), ratio \(k): \(answer.warnings)")
            #expect(!plain.warnings.contains(Simplex.refusedPresolveRay), "cost \(c), ratio \(k)")
        }
    }

    /// No record, no second solve: `min x + y`, `x + y ≥ 1`, x, y ≥ 0 has the optimum 1 and
    /// the answer carries no such warning.
    @Test(arguments: [InteriorPoint.Crossover.lite, .none])
    func withoutARecordNothingIsSolvedAgain(_ crossover: InteriorPoint.Crossover) async throws {
        let lp = Self.model(c: [1, 1], rows: [[1, 1]], rl: [1], ru: [Self.inf])
        #expect(Presolve.run(lp).unboundedColumn == nil)
        let answer = try await InteriorPoint(crossover: crossover).solve(lp)
        #expect(answer.status == .optimal, "\(answer.status)")
        if let value = answer.objectiveValue { #expect(abs(value - 1) <= 1e-6, "\(value)") }
        #expect(!answer.warnings.contains(Simplex.refusedPresolveRay))
    }
}
