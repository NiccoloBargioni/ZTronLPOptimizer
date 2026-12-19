import Foundation
import Testing
@testable import ZTronLPCore
import ZTronLPNumerics
import ZTronLPTestSupport
@testable import ZTronLPSimplex
@testable import ZTronLPInteriorPoint

private let pinf = Double.infinity
private func lpOf(c: [Double], rows: [[Double]], rl: [Double], ru: [Double], xl: [Double], xu: [Double]) -> CompiledLP {
    var t: [(row: Int, col: Int, value: Double)] = []
    for (i, r) in rows.enumerated() { for (j, v) in r.enumerated() where v != 0 { t.append((row: i, col: j, value: v)) } }
    return CompiledLP(a: SparseCSC.fromTriplets(rows: rows.count, cols: c.count, t), c: c, xl: xl, xu: xu, rl: rl, ru: ru)
}
private func hex(_ x: Double) -> String { x.isInfinite ? (x > 0 ? "inf" : "-inf") : String(format: "%a", x) }

@Suite struct ZZReviewProbe2Tests {
    @Test func dumpSeeds() async throws {
        for seed in [UInt64(2), 37, 66] {
            var base = ConstructedOptions()
            base.degenerate = seed % 5 == 1
            base.freeColumns = seed % 5 == 2
            base.rangeRows = seed % 5 == 3
            base.maximize = seed % 5 == 4
            let constructed = InstanceGenerator.constructedOptimum(
                rows: 8 + Int(seed % 9), columns: 20 + Int(seed % 13), seed: 7_000 + seed, options: base)
            let planted = InstanceGenerator.planted(constructed, columns: 4, seed: seed, kinds: [.freeSingleton])
            let lp = planted.lp.relaxed()
            let pre = Presolve.run(lp)
            print("DUMP seed \(seed) n \(lp.n) m \(lp.m) sense \(lp.sense) unbounded \(String(describing: pre.unboundedColumn)) dir \(pre.unboundedDirection)")
            print("DUMP c " + lp.c.map(hex).joined(separator: " "))
            print("DUMP xl " + lp.xl.map(hex).joined(separator: " "))
            print("DUMP xu " + lp.xu.map(hex).joined(separator: " "))
            print("DUMP rl " + lp.rl.map(hex).joined(separator: " "))
            print("DUMP ru " + lp.ru.map(hex).joined(separator: " "))
            var trip: [String] = []
            for j in 0..<lp.n { for p in lp.a.range(ofColumn: j) { trip.append("\(lp.a.rowIndex[p]),\(j),\(hex(lp.a.values[p]))") } }
            print("DUMP a " + trip.joined(separator: " "))
            if let ray = pre.unboundedColumnRay() {
                print("DUMP ray " + ray.map(hex).joined(separator: " "))
                print("DUMP rayCheck \(String(describing: lp.rayCheck(ray)))")
            }
            print("DUMP end")
        }
    }

    @Test func placementAndOtherAnswers() async throws {
        var models: [(String, CompiledLP)] = []
        // a refused record (thin empty column z) beside a rest that is infeasible and that presolve does not see
        models.append(("refusedBesideInfeasible", lpOf(c: [1, 1, -1e-9], rows: [[1, 1, 0], [1, -1, 0]], rl: [4, -pinf], ru: [pinf, -2.5], xl: [0, 0, 0], xu: [3, 3, pinf])))
        // a fall of 1.001 for each unit of x, with a free singleton that moves 1e9 times as far
        models.append(("robustFallFarSingleton", lpOf(c: [-1, 1e-12], rows: [[1, 1e-9]], rl: [0], ru: [0], xl: [0, -pinf], xu: [pinf, pinf])))
        // the same with a singleton that moves 1e3 times as far: fall 1e-3 for each unit of the largest entry
        models.append(("robustFallNearSingleton", lpOf(c: [-1, 1e-6], rows: [[1, 1e-3]], rl: [0], ru: [0], xl: [0, -pinf], xu: [pinf, pinf])))
        // thin fall that exists only after P6 moved a cost
        models.append(("thinAfterP6", lpOf(c: [1, 1 - 1e-9], rows: [[1, 1]], rl: [2], ru: [2], xl: [-pinf, 0], xu: [pinf, pinf])))
        for (name, lp) in models {
            let pre = Presolve.run(lp)
            print("PROBE2 \(name): presolve outcome=\(pre.outcome) record=\(String(describing: pre.unboundedColumn)) reduced=\(pre.reduced.m)x\(pre.reduced.n) ray=\(String(describing: pre.unboundedColumnRay())) check=\(String(describing: pre.unboundedColumnRay().map { lp.rayCheck($0) as Any }))")
            for method in [Simplex.Method.dual, .primal] {
                let with = try await Simplex(method).solve(lp)
                let without = try await Simplex(method, presolve: false).solve(lp)
                print("PROBE2 \(name) simplex \(method): with=\(with.status) obj=\(String(describing: with.objectiveValue)) refusedWarning=\(with.warnings.contains(Simplex.refusedPresolveRay)) iters=\(with.iterations) | without=\(without.status) obj=\(String(describing: without.objectiveValue))")
            }
            for crossover in [InteriorPoint.Crossover.lite, .none] {
                let with = try await InteriorPoint(crossover: crossover).solve(lp)
                let without = try await InteriorPoint(crossover: crossover, presolve: false).solve(lp)
                print("PROBE2 \(name) ipm \(crossover): with=\(String(describing: with.status).prefix(60)) obj=\(String(describing: with.objectiveValue)) refusedWarning=\(with.warnings.contains(Simplex.refusedPresolveRay)) iters=\(with.iterations) | without=\(String(describing: without.status).prefix(60)) iters=\(without.iterations)")
            }
        }
    }
}
