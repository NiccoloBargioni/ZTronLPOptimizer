// show <family> <seed> <engine>: one answer with its warnings
import Foundation
@testable import ZTronLPCore
import ZTronLPNumerics
@testable import ZTronLPSimplex
@testable import ZTronLPInteriorPoint
@testable import ZTronLPTestSupport
@main struct Main {
    static func main() async throws {
        let arguments = CommandLine.arguments
        let family = arguments[1], k = Int(arguments[2])!, name = arguments[3]
        let lp: CompiledLP
        if family.hasPrefix("thinx") { lp = thinner(k, Double(family.dropFirst(5))!) }
        else {
            switch family {
            case "decimals": lp = Decimals.typed(UInt64(k))
            case "gap": lp = gapModel(k).lp
            case "parallel": lp = Parallel.lp(UInt64(k))
            case "big": lp = bigModel(k).lp
            case "cancel": lp = cancelModel(k).lp
            case "wholly": lp = cancelModel(k, wholly: true).lp
            default: lp = thin(k).lp
            }
        }
        let status: SolveStatus, warnings: [String], objective: Double?, ray: [Double]?
        if name == "interior" { let a = try await InteriorPoint().solve(lp); (status, warnings, objective, ray) = (a.status, a.warnings, a.objectiveValue, a.crossover?.primalRay ?? a.presolveRay) }
        else { let a = try await Simplex(name == "dual" ? .dual : .primal).solve(lp); (status, warnings, objective, ray) = (a.status, a.warnings, a.objectiveValue, a.primalRay) }
        print("\(family) \(k) \(name): \(status) \(objective.map { "\($0)" } ?? "")")
        for w in warnings { print("   - \(w.prefix(420))") }
        if let ray {
            let largest = ray.reduce(0) { max($0, abs($1)) }
            var fall = 0.0, magnitude = 0.0, sizes = 0.0
            for j in 0..<lp.n { fall -= lp.c[j] * ray[j]; magnitude += abs(lp.c[j] * ray[j]); sizes += max(1, abs(lp.c[j])) * abs(ray[j]) }
            let rows = lp.compensatedRowActivity(at: ray).reduce(0) { $0 + abs($1) }
            print("   fall \(fall / largest) terms \(magnitude / largest) relative \(fall / max(largest, magnitude)) sizes \((sizes + rows) / largest) share of the sizes \(fall / (sizes + rows)) whole \(lp.wholeRay(near: ray) != nil)")
        }
    }
}
