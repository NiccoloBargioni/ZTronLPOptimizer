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
        let marker = "presolve used rules whose rays are not mapped back"
        for power in [6, 10, 12, 14, 15, 16, 17, 18, 20] {
            let lp = thinPlant(0, fall: pow(2, -Double(power)))
            for method in [Simplex.Method.dual, .primal] {
                let a = try await Simplex(method).solve(lp)
                print("thin plant 2^-\(power) \(method): \(a.status), solved again \(a.warnings.contains { $0.contains(marker) }) \(a.warnings.map { $0.prefix(90) })")
            }
        }
        for (name, lp) in [("million", Merged.all[0].lp), ("thousand", Merged.all[1].lp), ("wholly 29", cancelModel(29, wholly: true).lp), ("thin", thinPlant(0, fall: 0x1p-16)), ("decimals", Decimals.typed(879))] {
            var context = SolveContext()
            context.progress = { print("      \("\($0)".prefix(150))") }
            for method in [Simplex.Method.dual, .primal] {
                let a = try await Simplex(method).solve(lp), p = try await Simplex(method, presolve: false).solve(lp)
                print("\(name) \(method): \(a.status) \(a.objectiveValue ?? .nan) iterations \(a.iterations) plain \(p.status) \(p.objectiveValue ?? .nan) \(p.iterations); \(a.warnings.map { $0.prefix(120) })")
            }
            let a = try await InteriorPoint().solve(lp, context: context)
            print("\(name) interior: \(a.status) \(a.objectiveValue ?? .nan)")
        }
    }
}
