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
        let marker = "presolve used rules whose rays are not mapped back", stands = "the answer is the one of the presolved"
        for seed in UInt64(0)..<40 {
            let lp = thinPlant(seed, fall: 0x1p-16), pre = Presolve.run(lp)
            let r = try await InteriorPoint(presolve: false).solve(pre.reduced), p = try await InteriorPoint(presolve: false).solve(lp)
            var line = "seed \(seed): reduced \(r.status) \(r.iterations), as given \(p.status) \(p.iterations)"
            if r.iterations < p.iterations {
                for k in r.iterations...p.iterations {
                    let a = try await InteriorPoint(maxIterations: k).solve(lp)
                    line += "; \(k): \(a.status) again \(a.warnings.filter { $0.contains(marker) }.count) stands \(a.warnings.filter { $0.contains(stands) }.count)"
                }
            }
            print(line)
        }
        for power in [15, 16, 17, 18, 20] { for method in [Simplex.Method.dual, .primal] {
            let lp = thinPlant(0, fall: pow(2, -Double(power))), a = try await Simplex(method).solve(lp)
            print("2^-\(power) \(method): \(a.status) rayCheck \(lp.rayCheck(a.primalRay!).map { "\($0)" } ?? "passes") at 0 \(lp.rayCheck(a.primalRay!, tolerance: 0).map { "\($0)" } ?? "passes")")
        } }
    }
}
