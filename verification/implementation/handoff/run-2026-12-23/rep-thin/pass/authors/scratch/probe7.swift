// probe7 <mps file> <seconds>: the relaxation without presolve, by both methods, with whichever modules are linked
import Foundation
@testable import ZTronLPCore
import ZTronLPNumerics
@testable import ZTronLPSimplex

@main struct Main {
    static func main() async throws {
        setvbuf(stdout, nil, _IOLBF, 0)
        let lp = try MPSFormat.read(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1])).relaxed()
        let seconds = Double(CommandLine.arguments[2])!
        print("\(lp.m) rows, \(lp.n) columns, \(lp.nnz) entries")
        for (name, method) in [("dual", Simplex.Method.dual), ("primal", .primal)] {
            for presolve in [false] {
                var context = SolveContext()
                context.timeLimit = seconds
                let from = Date()
                let a = try await Simplex(method, presolve: presolve).solve(lp, context: context)
                let ray = a.primalRay.map { r in "ray of \(r.filter { $0 != 0 }.count) entries, largest \(r.map(abs).max() ?? 0), whole \(lp.wholeRay(near: r) != nil), falls by \(-lp.objective(at: r) + lp.c0)" } ?? "no ray"
                print("\(name) presolve \(presolve): \(a.status) \(a.objectiveValue.map { "\($0)" } ?? "-") bound \(a.bound.map { "\($0)" } ?? "-") \(a.iterations) iterations, \(String(format: "%.2f", Date().timeIntervalSince(from))) s, \(ray) \(a.warnings.map { String($0.prefix(220)) })")
            }
        }
    }
}
