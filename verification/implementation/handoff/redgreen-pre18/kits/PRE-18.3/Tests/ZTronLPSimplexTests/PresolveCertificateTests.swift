// Specification v0.2 §7.5 (group PRE-18): a reduced problem that ends infeasible or unbounded
// after rules of the presolve beyond v0.1 has a ray in the reduced space that nothing maps
// back. The simplex then solves the problem as given without presolve and returns that
// answer and its certificate, with one warning that names the second solve.

import Testing
import ZTronLPCore
import ZTronLPSimplex
import ZTronLPTestSupport

@Suite struct PresolveCertificateTests {
    /// The first `count` seeds whose certificate base the presolve reduces without recording a
    /// column of the base itself as improving forever (the open finding
    /// `noColumnOfAPlantedProblemIsRecordedAsImprovingForever`: such a base is answered from
    /// the record whatever is planted on it), and the seeds left out before them.
    static func bases(_ count: Int) -> (kept: [(seed: UInt64, base: PlantedInstance)], leftOut: [UInt64]) {
        var kept: [(seed: UInt64, base: PlantedInstance)] = []
        var leftOut: [UInt64] = []
        var seed: UInt64 = 0
        while kept.count < count && seed < UInt64(4 * count) {
            let base = InstanceGenerator.certificateBase(seed)
            if Presolve.run(base.lp).unboundedColumn == nil { kept.append((seed, base)) } else { leftOut.append(seed) }
            seed += 1
        }
        return (kept, leftOut)
    }

    /// PRE-18.2: 50 seeds of `plantedInfeasible`, both methods with their default presolve:
    /// "infeasible", a dual ray that passes `farkasGap` on the problem as given, and the
    /// warning of the second solve, once.
    @Test func anInfeasibleReducedProblemIsCertifiedOnTheOriginal() async throws {
        let bases = Self.bases(50)
        #expect(bases.kept.count == 50)
        let warning = Simplex.certificateSolveWarning(reducedEnded: "infeasible")
        var statuses: [String: Int] = [:]
        var certified = 0
        var warned = 0
        var withoutPresolve = 0
        for (seed, base) in bases.kept {
            let lp = InstanceGenerator.plantedInfeasible(base, seed: seed).lp
            let pre = Presolve.run(lp)
            #expect(pre.outcome == .reduced && pre.usedRulesBeyondV01 && pre.unboundedColumn == nil, "seed \(seed)")
            // The decision, as the engine asks it.
            #expect(Simplex.certificateSolve(after: pre, reducedStatus: .infeasible) == warning)
            #expect(Simplex.certificateSolve(after: pre, reducedStatus: .optimal) == nil)
            #expect(Simplex.certificateSolve(after: .identity(lp), reducedStatus: .infeasible) == nil)
            for method in [Simplex.Method.dual, .primal] {
                let analysis = try await Simplex(method).solve(lp)
                statuses["\(method) \(analysis.status)", default: 0] += 1
                #expect(analysis.status == .infeasible, "seed \(seed), \(method): \(analysis.status)")
                if let ray = analysis.dualRay, ray.count == lp.m, farkasGap(lp, ray) > 1e-9 { certified += 1 }
                #expect(analysis.dualRay.map { $0.count == lp.m && farkasGap(lp, $0) > 1e-9 } == true, "seed \(seed), \(method)")
                let count = analysis.warnings.filter { $0 == warning }.count
                warned += count
                #expect(count == 1, "seed \(seed), \(method): \(analysis.warnings)")
                // The answer is the one of the solve without presolve.
                let plain = try await Simplex(method, presolve: false).solve(lp)
                if plain.status == .infeasible, plain.dualRay == analysis.dualRay { withoutPresolve += 1 }
                #expect(plain.status == analysis.status && plain.dualRay == analysis.dualRay, "seed \(seed), \(method)")
            }
        }
        print(
            "PRE-18.2 infeasible plant, 50 seeds x 2 methods (left out \(bases.leftOut)): statuses \(statuses.sorted { $0.key < $1.key }); "
                + "dual ray passes farkasGap \(certified); second-solve warning \(warned); same ray as without presolve \(withoutPresolve)")
    }

    /// PRE-18.3: 50 seeds of `plantedUnbounded`, both methods with their default presolve:
    /// "unbounded", a primal ray that passes `isImprovingRay` on the problem as given, and
    /// the warning of the second solve, once.
    @Test func anUnboundedReducedProblemIsCertifiedOnTheOriginal() async throws {
        let bases = Self.bases(50)
        #expect(bases.kept.count == 50)
        let warning = Simplex.certificateSolveWarning(reducedEnded: "unbounded")
        var statuses: [String: Int] = [:]
        var certified = 0
        var warned = 0
        var withoutPresolve = 0
        for (seed, base) in bases.kept {
            let lp = InstanceGenerator.plantedUnbounded(base, seed: seed).lp
            let pre = Presolve.run(lp)
            #expect(pre.outcome == .reduced && pre.usedRulesBeyondV01 && pre.unboundedColumn == nil, "seed \(seed)")
            // The decision, as the engine asks it: unbounded, and where neither can be told.
            #expect(Simplex.certificateSolve(after: pre, reducedStatus: .unbounded) == warning)
            #expect(
                Simplex.certificateSolve(after: pre, reducedStatus: .infeasibleOrUnbounded)
                    == Simplex.certificateSolveWarning(reducedEnded: "infeasible or unbounded"))
            #expect(Simplex.certificateSolve(after: pre, reducedStatus: .numericalFailure(Simplex.unverifiedRay)) == nil)
            #expect(Simplex.certificateSolve(after: .identity(lp), reducedStatus: .unbounded) == nil)
            #expect(Simplex.certificateSolve(after: .identity(lp), reducedStatus: .infeasibleOrUnbounded) == nil)
            for method in [Simplex.Method.dual, .primal] {
                let analysis = try await Simplex(method).solve(lp)
                statuses["\(method) \(analysis.status)", default: 0] += 1
                #expect(analysis.status == .unbounded, "seed \(seed), \(method): \(analysis.status)")
                if let ray = analysis.primalRay, ray.count == lp.n, isImprovingRay(lp, ray) { certified += 1 }
                #expect(analysis.primalRay.map { $0.count == lp.n && isImprovingRay(lp, $0) } == true, "seed \(seed), \(method)")
                let count = analysis.warnings.filter { $0 == warning }.count
                warned += count
                #expect(count == 1, "seed \(seed), \(method): \(analysis.warnings)")
                // The answer is the one of the solve without presolve.
                let plain = try await Simplex(method, presolve: false).solve(lp)
                if plain.status == .unbounded, plain.primalRay == analysis.primalRay { withoutPresolve += 1 }
                #expect(plain.status == analysis.status && plain.primalRay == analysis.primalRay, "seed \(seed), \(method)")
            }
        }
        print(
            "PRE-18.3 unbounded plant, 50 seeds x 2 methods (left out \(bases.leftOut)): statuses \(statuses.sorted { $0.key < $1.key }); "
                + "primal ray passes isImprovingRay \(certified); second-solve warning \(warned); same ray as without presolve \(withoutPresolve)")
    }
}
