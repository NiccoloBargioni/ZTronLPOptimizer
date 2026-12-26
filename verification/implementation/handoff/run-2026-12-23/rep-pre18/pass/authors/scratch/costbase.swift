import Foundation
@testable import ZTronLPCore
import ZTronLPNumerics
@testable import ZTronLPSimplex
@testable import ZTronLPInteriorPoint
@testable import ZTronLPTestSupport
@main struct Main {
    static func main() async throws {
        let marker = "presolve used rules whose rays are not mapped back"
        for (rows, columns) in [(30, 70), (60, 150), (120, 280)] {
            var options = ConstructedOptions(); options.degenerate = false
            let c = InstanceGenerator.constructedOptimum(rows: rows, columns: columns, seed: 7, options: options)
            let base = InstanceGenerator.planted(c, columns: 8, seed: 7)
            for (name, lp) in [("infeasible", InstanceGenerator.plantedInfeasible(base, seed: 7).lp), ("unbounded", InstanceGenerator.plantedUnbounded(base, seed: 7).lp)] {
                for method in [Simplex.Method.dual, .primal] {
                    var best = Double.infinity, answer: SimplexAnalysis! = nil
                    for _ in 0..<2 { let t = DispatchTime.now().uptimeNanoseconds; answer = try await Simplex(method).solve(lp); best = min(best, Double(DispatchTime.now().uptimeNanoseconds - t) * 1e-9) }
                    var check = ""
                    
                    setvbuf(stdout, nil, _IOLBF, 0); print("\(name) \(lp.m)x\(lp.n) \(lp.nnz) entries \(method): \(answer.status), again \(answer.warnings.contains { $0.contains(marker) }), \(String(format: "%.4f", best)) s\(check)")
                }
            }
        }
    }
}
