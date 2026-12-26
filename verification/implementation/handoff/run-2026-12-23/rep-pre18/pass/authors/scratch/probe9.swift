// probe9 <family> <first> <count>: why a claim of infeasible is not proved, by the size of the gap
import Foundation
@testable import ZTronLPCore
import ZTronLPNumerics
@testable import ZTronLPSimplex
@testable import ZTronLPInteriorPoint
@testable import ZTronLPTestSupport
@main struct Main {
    static func main() async throws {
        let arguments = CommandLine.arguments
        let family = arguments[1], first = Int(arguments[2])!, count = Int(arguments[3])!
        var table = [String: Int](), examples = [String: [Int]]()
        for k in first..<(first + count) {
            let (lp, gap, terms) = family == "cancel" ? cancelModel(k) : family == "big" ? bigModel(k) : { let t = gapModel(k); return (t.lp, t.gap, 1.0) }()
            let original = lp.relaxed().withoutScaleFactors
            guard let pre = Presolve.run(original, tolerances: .default, mode: .full, options: Presolve.Options(), stop: { false }), case .reduced = pre.outcome, pre.usedRulesBeyondV01 else { continue }
            let method = Simplex.Method.dual
            let simplex = Simplex(method)
            let scaled = Scaler.scale(pre.reduced, mode: simplex.scaling)
            var engine = simplex.engine(on: scaled, given: pre.reduced, context: SolveContext(), sink: EventSink(nil))
            var gate = WorkGate(deadline: Deadline.after(seconds: nil))
            let run = try await engine.run(method: method, warmStart: .none, cutoff: nil, iterationLimit: nil, gate: &gate)
            guard case .infeasible = run.publicStatus else { continue }
            var claim = Simplex.postsolved(run, presolve: pre, original: original, seconds: 0, warnings: [], relativeRule: .default)
            let verdict = simplex.mappedCertificate(of: &claim, by: run, presolve: pre, on: original)
            let decade = gap > 0 ? "gap 1e\(Int(log10(gap).rounded(.down)))" : "no gap"
            let within = Simplex.reducedClaimIsWithinRounding(run, presolve: pre, original: original, tolerance: 1e-7)
            var parts = "claim \(String("\(claim.status)".prefix(16)))"
            if let ray = claim.dualRay {
                let moved = Simplex.withEveryBoundMovedOut(original)
                parts += " moved holds \(moved.farkasCheck(ray).certifies) leaves out \(Simplex.leavesOutAColumn(ray, of: original))"
                if verdict == .passes, count < 60 { print("\(k): gap \(gap) terms \(terms) stored \(original.farkasCheck(ray)) moved \(moved.farkasCheck(ray)) y \(ray)") }
            }
            let key = "\(decade) \(verdict): within rounding \(within), \(parts)"
            table[key, default: 0] += 1
            examples[key, default: []].append(k)
        }
        for (key, value) in table.sorted(by: { $0.key < $1.key }) { print("\(family) \(key): \(value) \((examples[key] ?? []).prefix(5))") }
    }
}
