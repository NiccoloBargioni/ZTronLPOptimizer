// steps: one line per solve with what the later steps said, and the exact proof of its claim
import Foundation
@testable import ZTronLPCore
import ZTronLPNumerics
@testable import ZTronLPSimplex
@testable import ZTronLPInteriorPoint
@testable import ZTronLPTestSupport
func said(_ w: [String]) -> String {
    var s: [String] = []
    if w.contains(where: { $0.contains("presolve used rules whose rays are not mapped back") }) { s.append("again") }
    if w.contains(Simplex.betterCertificateWarning) { s.append("betterCertificate") }
    if w.contains(Simplex.pointPastTheCertificateWarning) { s.append("pointPastCertificate") }
    if w.contains(where: { $0.hasSuffix("the answer is as it was, and is not proved") }) { s.append("asItWas") }
    if w.contains(where: { $0.hasPrefix("the checker accepts the point of \"unbounded\"") }) { s.append("accepted:" + (w.contains { $0.hasSuffix("the claim is not proved") } ? "left" : "later")) }
    if w.contains(where: { $0.hasPrefix("the point of \"unbounded\" misses") }) { s.append("misses") }
    return s.isEmpty ? "-" : s.joined(separator: "+")
}
func proof(_ a: SimplexAnalysis, _ lp: CompiledLP, _ m: Simplex.Method) -> String {
    switch a.status {
    case .infeasible: a.dualRay.map { Simplex.proofThatNonePasses($0, on: lp, exactZeros: true) != nil ? "exact" : Simplex.leavesOutAColumn($0, of: lp) ? "leaves out" : "rounding" } ?? "none"
    case .unbounded: a.primalRay.map { lp.wholeRay(near: $0) != nil ? "whole" : Simplex(m).hasRayWithNoTolerance(beside: $0, from: a.basis, on: lp) ? "basis" : "open" } ?? "none"
    default: "-"
    }
}
@main struct Main {
    static func main() async throws {
        let further: [UInt64] = [10141, 10245, 11339, 16289, 16789, 17293, 17846, 19893, 2851, 3455, 4286, 4736, 6680, 6898, 7470, 12782, 13064, 14343, 18960, 3502, 3767, 9719,
            2238, 2947, 7038, 7216, 7830, 8621, 9205, 9417, 9557, 9804, 10431, 13004, 14089, 17161, 18944, 19489, 20661, 20726, 20888, 21180]
        for m in [Simplex.Method.dual, .primal] {
            for seed in Array(0..<1500) + further {
                let lp = Parallel.lp(seed), a = try await Simplex(m).solve(lp)
                print("parallel \(seed) \(m) \(a.status) \(said(a.warnings)) \(proof(a, lp, m)) \(a.objectiveValue.map { "\($0)" } ?? "-") \(a.iterations)")
            }
            for seed in UInt64(0)..<1000 {
                let lp = Decimals.typed(seed), a = try await Simplex(m).solve(lp)
                print("decimals \(seed) \(m) \(a.status) \(said(a.warnings)) \(proof(a, lp, m)) \(a.objectiveValue.map { "\($0)" } ?? "-") \(a.iterations)")
            }
            for seed in UInt64(0)..<20 {
                let lp = Decimals.typed(seed, columns: 30...80, rows: 20...60, filled: 0.15), a = try await Simplex(m).solve(lp)
                print("larger \(seed) \(m) \(a.status) \(said(a.warnings)) \(proof(a, lp, m)) \(a.objectiveValue.map { "\($0)" } ?? "-") \(a.iterations)")
            }
        }
    }
}
