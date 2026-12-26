import Foundation
@testable import ZTronLPCore
import ZTronLPNumerics
@testable import ZTronLPSimplex
@testable import ZTronLPInteriorPoint
@testable import ZTronLPTestSupport
func thinPlant(_ seed: UInt64, fall: Double) -> CompiledLP {
    let plant = InstanceGenerator.plantedUnbounded(InstanceGenerator.certificateBase(seed), seed: seed)
    var c = plant.lp.c
    c[plant.columns[0]] = -20
    c[plant.columns[2]] = 20 - fall
    return plant.lp.withObjective(c)
}
@main struct Main {
    static func main() async throws {
        for seed in UInt64(0)..<12 {
            let lp = thinPlant(seed, fall: 0x1p-16), pre = Presolve.run(lp)
            for method in [Simplex.Method.dual, .primal] {
                let r = try await Simplex(method, presolve: false).solve(pre.reduced), p = try await Simplex(method, presolve: false).solve(lp)
                let a = try await Simplex(method, maxIterations: r.iterations).solve(lp)
                let b = try await Simplex(method, maxIterations: r.iterations + 1).solve(lp)
                print("seed \(seed) \(method): recorded column \(pre.unboundedColumn != nil), reduced \(r.status) \(r.iterations), as given \(p.status) \(p.iterations); limit \(r.iterations): \(a.status) \(a.iterations) \(a.warnings.map { $0.prefix(60) }); limit +1: \(b.status) \(b.warnings.count)")
            }
        }
        for (name, lp) in [("million", Merged.all[0].lp), ("thousand", Merged.all[1].lp), ("wholly 29", cancelModel(29, wholly: true).lp)] {
            let pre = Presolve.run(lp)
            for method in [Simplex.Method.dual, .primal] {
                let r = try await Simplex(method, presolve: false).solve(pre.reduced)
                let passes = r.dualRay.map { lp.farkasCheck(pre.expandDual($0, objective: false)).certifies }
                print("\(name) \(method): reduced alone \(r.status), its mapped ray passes \(passes.map { "\($0)" } ?? "-")")
                for limit in 1...4 {
                    let a = try await Simplex(method, maxIterations: limit).solve(lp)
                    print("   limit \(limit): \(a.status) \(a.objectiveValue ?? .nan) \(a.iterations) \(a.warnings.map { $0.prefix(50) })")
                }
            }
        }
    }
}
