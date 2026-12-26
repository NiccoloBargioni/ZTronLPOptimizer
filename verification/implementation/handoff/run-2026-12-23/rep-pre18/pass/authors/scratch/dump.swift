// dump: the smallest models with a property, as Swift literals
import Foundation
@testable import ZTronLPCore
import ZTronLPNumerics
@testable import ZTronLPSimplex
@testable import ZTronLPInteriorPoint
@testable import ZTronLPTestSupport
func literal(_ v: [Double]) -> String { "[" + v.map { $0 == .infinity ? "inf" : $0 == -.infinity ? "-inf" : $0 == $0.rounded() && abs($0) < 1e15 ? "\(Int($0))" : "\($0)" }.joined(separator: ", ") + "]" }
func show(_ name: String, _ lp: CompiledLP) {
    print("// \(name): \(lp.m) rows, \(lp.n) columns")
    print("rows: [" + (0..<lp.m).map { i in literal((0..<lp.n).map { j in var v = 0.0; for p in lp.a.colStart[j]..<lp.a.colStart[j + 1] where Int(lp.a.rowIndex[p]) == i { v = lp.a.values[p] }; return v }) }.joined(separator: ",\n       ") + "],")
    print("rl: \(literal(lp.rl)), ru: \(literal(lp.ru)),\nc: \(literal(lp.c)), xl: \(literal(lp.xl)), xu: \(literal(lp.xu))")
}
func claim(_ lp: CompiledLP, _ method: Simplex.Method) async throws -> (SimplexAnalysis, SimplexAnalysis, Simplex.MappedCertificate, Presolve, CompiledLP)? {
    let original = lp.relaxed().withoutScaleFactors
    guard let pre = Presolve.run(original, tolerances: .default, mode: .full, options: Presolve.Options(), stop: { false }), case .reduced = pre.outcome, pre.usedRulesBeyondV01 else { return nil }
    let simplex = Simplex(method)
    let scaled = Scaler.scale(pre.reduced, mode: simplex.scaling)
    var engine = simplex.engine(on: scaled, given: pre.reduced, context: SolveContext(), sink: EventSink(nil))
    var gate = WorkGate(deadline: Deadline.after(seconds: nil))
    let run = try await engine.run(method: method, warmStart: .none, cutoff: nil, iterationLimit: nil, gate: &gate)
    let before = Simplex.postsolved(run, presolve: pre, original: original, seconds: 0, warnings: [], relativeRule: .default)
    var after = before
    let certificate = simplex.mappedCertificate(of: &after, by: run, presolve: pre, on: original)
    return (before, after, certificate, pre, original)
}
@main struct Main {
    static func main() async throws {
        var best: (Int, String, CompiledLP)? = nil
        for k in 0..<1000 {
            let lp = Decimals.typed(UInt64(k))
            guard let d = try await claim(lp, .dual), let p = try await claim(lp, .primal), d.2 == .proves, p.2 == .proves, d.0.primalRay != d.1.primalRay, p.0.primalRay != p.1.primalRay else { continue }
            if best == nil || lp.m * lp.n < best!.0 { best = (lp.m * lp.n, "decimals \(k), presolve's ray \(d.0.primalRay!), the run's \(d.1.primalRay!)", lp) }
        }
        if let best { show(best.1, best.2) }
        best = nil
        for k in [29, 519, 795, 2086, 4307, 4407, 4655, 4794, 4856, 5864] {
            let lp = cancelModel(k, wholly: true).lp
            guard let d = try await claim(lp, .dual), let p = try await claim(lp, .primal), d.2 == .passes, p.2 == .passes else { continue }
            let alone = Simplex.proofThatNonePasses(d.0.dualRay!, on: d.4, exactZeros: true) != nil || (Simplex.withEveryBoundMovedOut(d.4).farkasCheck(d.0.dualRay!).certifies && !Simplex.leavesOutAColumn(d.0.dualRay!, of: d.4))
            print("wholly \(k): \(lp.m)x\(lp.n) the checker's share alone proves \(alone)")
            if best == nil || lp.m * lp.n < best!.0 { best = (lp.m * lp.n, "wholly \(k)", lp) }
        }
        if let best { show(best.1, best.2) }
        for power in [14, 15, 16, 17, 18, 20] {
            let fall = pow(2, -Double(power))
            let lp = denseLP(c: [19.5 - fall, -19.5], rows: [[1, -1], [2, -2]], rl: [0, 0], ru: [0, 0])
            for method in [Simplex.Method.dual, .primal] {
                let found = try await claim(lp, method)
                let answer = try await Simplex(method).solve(lp)
                print("fall 2^-\(power) \(method): claim \(found.map { "\($0.0.status) \($0.2)" } ?? "none"), answer \(answer.status), warnings \(answer.warnings.count)")
            }
        }
        for m in Merged.all { for method in [Simplex.Method.dual, .primal] { let found = try await claim(m.lp, method); print("\(m.name) \(method): \(found.map { "\($0.0.status) \($0.2)" } ?? "none")") } }
    }
}
