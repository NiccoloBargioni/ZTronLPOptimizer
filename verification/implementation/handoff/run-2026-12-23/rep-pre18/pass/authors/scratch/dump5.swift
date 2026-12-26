import Foundation
@testable import ZTronLPCore
import ZTronLPNumerics
@testable import ZTronLPSimplex
@testable import ZTronLPInteriorPoint
@testable import ZTronLPTestSupport
@main struct Main {
    static func main() async throws {
        let marker = "presolve used rules whose rays are not mapped back"
        for (name, lp) in [("million", Merged.all[0].lp), ("thousand", Merged.all[1].lp), ("wholly 29", cancelModel(29, wholly: true).lp), ("cancel 4", cancelModel(4, wholly: false).lp)] {
            for method in [Simplex.Method.dual, .primal] {
                var context = SolveContext()
                context.progress = { if case .warning(let t) = $0, t.contains(marker) { withUnsafeCurrentTask { $0?.cancel() } } }
                let run = context
                let a = try await Task { try await Simplex(method).solve(lp, context: run) }.value
                print("\(name) \(method): \(a.status) ray passes \(a.dualRay.map { "\(lp.farkasCheck($0).certifies)" } ?? "-") \(a.warnings.map { $0.prefix(70) })")
            }
        }
    }
}
