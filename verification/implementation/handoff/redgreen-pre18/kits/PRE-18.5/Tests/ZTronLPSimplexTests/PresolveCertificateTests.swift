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

    /// PRE-18.5: where only the rules of v0.1 fired there is no second solve, and the rays of
    /// the reduced problem are mapped back as before. Two models, each with a singleton row
    /// (rule P2 of v0.1 fires, and no other rule does, under the default rules too) beside
    /// the plant of step 1 that presolve leaves to the engine: x_a + x_b ≥ 3, x_a + 2·x_b ≤ 1
    /// for the infeasible one, and for the unbounded one min −u with u − v ≤ 5, v − w ≤ 5,
    /// w − u ≤ 5. For each, presolve with `rules: .v01` (the decision says no second solve
    /// for what its reduced problem ends as, the reduced problem's ray mapped by
    /// `expandDual` / `expandPrimalRay` passes `farkasGap` / `isImprovingRay` on the model
    /// as given), and the default engine, both methods, answers with a certificate that
    /// passes the same check and no second-solve warning. `aDualRayIsHandedBackToTheRowThatCreatedTheBound`
    /// (`PresolveTests`) covers the mapping of one ray exactly; its model is decided by
    /// presolve itself under the default rules, so it cannot go through the engine.
    @Test func v01RaysAreStillMappedBack() async throws {
        let v01 = Presolve.Options(rules: .v01)
        // Columns: x_a, x_b (the plant); the third row, x_a ≥ ½, is a singleton row (P2).
        let infeasible = denseLP(c: [1, 1], rows: [[1, 1], [1, 2], [1, 0]], rl: [3, -inf, 0.5], ru: [inf, 1, inf])
        // Columns: u, v, w (the plant); the fourth row, u ≥ 1, is a singleton row (P2).
        let unbounded = denseLP(
            c: [-1, 0, 0], rows: [[1, -1, 0], [0, 1, -1], [-1, 0, 1], [1, 0, 0]],
            rl: [-inf, -inf, -inf, 1], ru: [5, 5, 5, inf])
        let secondSolve = Simplex.certificateSolveWarning(reducedEnded: "infeasible").prefix(40)
        var report: [String] = []
        for (name, lp, expected) in [("infeasible", infeasible, SolveStatus.infeasible), ("unbounded", unbounded, .unbounded)] {
            for options in [v01, Presolve.Options()] {
                let pre = Presolve.run(lp, options: options)
                #expect(pre.outcome == .reduced, "\(name)")
                #expect(pre.statistics.fired(.v01) > 0 && !pre.usedRulesBeyondV01, "\(name): only v0.1 rules fired")
                #expect(pre.reduced.m == lp.m - 1 && pre.reduced.n == lp.n, "\(name): the singleton row is gone, the columns stay")
                // No second solve for what the reduced problem ends as.
                for status in [expected, .infeasibleOrUnbounded, .optimal] {
                    #expect(Simplex.certificateSolve(after: pre, reducedStatus: status) == nil, "\(name) \(status)")
                }
                // The ray of the reduced problem, mapped back, certifies the model as given.
                for method in [Simplex.Method.dual, .primal] {
                    let reduced = try await Simplex(method, presolve: false).solve(pre.reduced)
                    #expect(reduced.status == expected, "\(name) reduced, \(method): \(reduced.status)")
                    if expected == .infeasible {
                        let ray = try #require(reduced.dualRay, "\(name) \(method)")
                        let mapped = pre.expandDual(ray, objective: false)
                        #expect(mapped.count == lp.m && farkasGap(lp, mapped) > 1e-9, "\(name) \(method): \(mapped)")
                        report.append("\(name) \(method) gap \(farkasGap(lp, mapped))")
                    } else {
                        let ray = try #require(reduced.primalRay, "\(name) \(method)")
                        let mapped = pre.expandPrimalRay(ray)
                        #expect(mapped.count == lp.n && isImprovingRay(lp, mapped), "\(name) \(method): \(mapped)")
                        report.append("\(name) \(method) ray \(mapped)")
                    }
                }
            }
            // The default engine: the same certificate on the model as given, no second solve.
            for method in [Simplex.Method.dual, .primal] {
                let analysis = try await Simplex(method).solve(lp)
                #expect(analysis.status == expected, "\(name) \(method): \(analysis.status)")
                #expect(!analysis.warnings.contains { $0.hasPrefix(secondSolve) }, "\(name) \(method): \(analysis.warnings)")
                #expect(!analysis.warnings.contains { $0.contains("specification v0.2 §7.5") }, "\(name) \(method): \(analysis.warnings)")
                if expected == .infeasible {
                    #expect(analysis.dualRay.map { $0.count == lp.m && farkasGap(lp, $0) > 1e-9 } == true, "\(name) \(method)")
                } else {
                    #expect(analysis.primalRay.map { $0.count == lp.n && isImprovingRay(lp, $0) } == true, "\(name) \(method)")
                }
            }
        }
        print("PRE-18.5 v0.1 rays mapped back: \(report)")
    }
}
