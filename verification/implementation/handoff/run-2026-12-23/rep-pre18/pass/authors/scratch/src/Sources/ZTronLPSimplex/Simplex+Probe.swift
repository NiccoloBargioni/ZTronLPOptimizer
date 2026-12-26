import ZTronLPCore
import ZTronLPNumerics

/// 0: as today. 1: candidate A (the engine's own check of the mapped certificate). 2: candidate B (the strict one).
package nonisolated(unsafe) var probeMode = 0
package struct Verdict: Sendable {
    package init(kind: String = "") { self.kind = kind }
    package var kind = ""
    package var a = false
    package var b = false
    package var none = false
    package var moved = false
    package var parts = ""
    package var seconds = 0.0
    package var fall = 0.0
    package var provable = false
}
package nonisolated(unsafe) var verdicts: [Verdict] = []

extension Verdict {
    /// 1: A both. 2: B both. 3: infeasible proved with nothing left out, unbounded by A. 4: infeasible by the engine's check with every bound moved out, unbounded by A.
    package var skips: Bool { [false, a, b, none, moved][probeMode] }
}

extension Simplex {
    package func judge(_ outcome: SimplexOutcome, presolve pre: Presolve, on original: CompiledLP) -> Verdict {
        var v = Verdict()
        let from = Deadline.now
        defer { v.seconds = 0 }
        switch outcome.status {
        case .infeasible:
            v.kind = "infeasible"
            guard let reducedRay = outcome.dualRay else { v.parts = "no ray"; return v }
            let ray = pre.expandDual(reducedRay, objective: false)
            let proof = [ray, ray.map { -$0 }].first { original.farkasCheck($0).certifies }
            let within = Self.reducedClaimIsWithinRounding(outcome, presolve: pre, original: original, tolerance: tolerances.primalFeasibility)
            v.a = proof != nil && !within
            let none = Self.proofThatNonePasses(ray, on: original, exactZeros: true) != nil
            let moved = Self.withEveryBoundMovedOut(original)
            let movedCheck = [ray, ray.map { -$0 }].contains { moved.farkasCheck($0).certifies && !Self.leavesOutAColumn($0, of: original) }
            v.b = none
            v.none = none
            v.moved = movedCheck && v.a
            v.parts = "farkas \(proof != nil) within \(within) none \(none) moved \(movedCheck) leaves \(proof.map { Self.leavesOutAColumn($0, of: original) } ?? false) share \(proof.flatMap { Self.shareThatUndoes($0, on: original) } ?? -1)"
        case .unbounded:
            v.kind = "unbounded"
            guard let reducedRay = outcome.primalRay else { v.parts = "no ray"; return v }
            let ray = pre.expandPrimalRay(reducedRay)
            let passes = original.rayCheck(ray, tolerance: tolerances.dualFeasibility) == nil
            let x = pre.expandPrimal(outcome.x)
            let basis = pre.expandBasis(outcome.basis, primal: outcome.x)
            let miss = Self.missByTheCheck(x, on: original)
            let zeros = [Double](repeating: 0, count: original.n + original.m)
            let own = original.optimalityViolation(x: x, y: [Double](repeating: 0, count: original.m), d: zeros, status: basis.status, tolerances: tolerances)?.primal ?? 0
            let whole = original.wholeRay(near: ray) != nil
            let exact = hasRayWithNoTolerance(beside: ray, from: basis, on: original)
            let largest = ray.reduce(0) { Swift.max($0, Swift.abs($1)) }
            var objective = 0.0, magnitude = 0.0
            for j in 0..<original.n { objective += original.c[j] * ray[j] / largest; magnitude += Swift.abs(original.c[j] * ray[j] / largest) }
            v.fall = -objective / Swift.max(1, magnitude)
            v.provable = original.provingRay(from: ray, tolerance: tolerances.dualFeasibility) != nil
            v.a = passes && miss <= 1
            v.none = v.a
            v.moved = v.a
            v.b = passes && miss <= 1 && own == 0 && (whole || exact)
            v.parts = "ray \(passes) miss \(miss) own \(own) whole \(whole) exact \(exact) basic \(basis.basic.count - original.m)"
        default: v.kind = "\(outcome.publicStatus)"
        }
        _ = from
        return v
    }
}
