// probe8 <family> <first> <count>: why a claim of unbounded is not proved: the parts of the check, with the claim's basis and with the one mapped without the duals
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
            let lp: CompiledLP
            switch family {
            case "decimals": lp = Decimals.typed(UInt64(k))
            case "gap": lp = gapModel(k).lp
            case "parallel": lp = Parallel.lp(UInt64(k))
            case "big": lp = bigModel(k).lp
            case "plants": lp = InstanceGenerator.plantedUnbounded(InstanceGenerator.certificateBase(UInt64(k)), seed: UInt64(k)).lp
            default: lp = thin(k).lp
            }
            let original = lp.relaxed().withoutScaleFactors
            guard let pre = Presolve.run(original, tolerances: .default, mode: .full, options: Presolve.Options(), stop: { false }), case .reduced = pre.outcome, pre.usedRulesBeyondV01 else { continue }
            for method in [Simplex.Method.dual, .primal] {
                let simplex = Simplex(method)
                let scaled = Scaler.scale(pre.reduced, mode: simplex.scaling)
                var engine = simplex.engine(on: scaled, given: pre.reduced, context: SolveContext(), sink: EventSink(nil))
                var gate = WorkGate(deadline: Deadline.after(seconds: nil))
                let run = try await engine.run(method: method, warmStart: .none, cutoff: nil, iterationLimit: nil, gate: &gate)
                guard case .unbounded = run.publicStatus else { continue }
                let claim = Simplex.postsolved(run, presolve: pre, original: original, seconds: 0, warnings: [], relativeRule: .default)
                guard claim.status == .unbounded, let ray = claim.primalRay else { table["\(method) claim \(claim.status)", default: 0] += 1; continue }
                let other = pre.expandBasis(run.basis, primal: run.x)
                let whole = original.wholeRay(near: ray) != nil
                let one = simplex.hasRayWithNoTolerance(beside: ray, from: claim.basis, on: original)
                let two = simplex.hasRayWithNoTolerance(beside: ray, from: other, on: original)
                let verdict = simplex.mappedCertificate(of: claim, by: run, presolve: pre, on: original)
                let key = "\(method) \(verdict): whole \(whole), exact from the claim's basis \(one), from the one without duals \(two), the same basis \(other == claim.basis), duals \(run.hasDualPoint)"
                table[key, default: 0] += 1
                examples[key, default: []].append(k)
            }
        }
        for (key, value) in table.sorted(by: { $0.key < $1.key }) { print("\(family) \(key): \(value) \((examples[key] ?? []).prefix(5))") }
    }
}
