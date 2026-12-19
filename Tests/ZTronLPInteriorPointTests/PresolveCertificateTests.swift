// Specification v0.2 §7.5 (group PRE-18, step 4): the interior point, like the simplex, solves
// the problem as given without presolve where a rule beyond v0.1 fired and the reduced
// problem ended infeasible or unbounded. The certificate is the ray of the crossover of
// that second solve (`InteriorPointAnalysis.crossover`).

import Testing
import ZTronLPCore
import ZTronLPInteriorPoint
import ZTronLPSimplex
import ZTronLPTestSupport

@Suite struct InteriorPointPresolveCertificateTests {
    /// The Farkas gap of `r` on `lp`, as `farkasGap` of the simplex tests computes it: with
    /// z = Aᵀr, the least rᵀs over the row bounds minus the most zᵀx over the column bounds.
    /// Positive for a proof of infeasibility.
    private static func farkasGap(_ lp: CompiledLP, _ r: [Double]) -> Double {
        var value = 0.0
        for i in 0..<lp.m where abs(r[i]) > 1e-9 {
            let bound = r[i] > 0 ? lp.rl[i] : lp.ru[i]
            if bound.isInfinite { return -.infinity }
            value += r[i] * bound
        }
        let z = lp.a.multiplyTranspose(r)
        for j in 0..<lp.n where abs(z[j]) > 1e-9 {
            let bound = z[j] > 0 ? lp.xu[j] : lp.xl[j]
            if bound.isInfinite { return -.infinity }
            value -= z[j] * bound
        }
        return value
    }

    /// Whether `ray` keeps the bounds and the rows of `lp` and improves its minimization
    /// objective, as `isImprovingRay` of the simplex tests decides it.
    private static func isImprovingRay(_ lp: CompiledLP, _ ray: [Double]) -> Bool {
        let tolerance = 1e-7 * (1 + (ray.map { abs($0) }.max() ?? 0))
        for j in 0..<lp.n {
            if ray[j] > tolerance && lp.xu[j] < .infinity { return false }
            if ray[j] < -tolerance && lp.xl[j] > -.infinity { return false }
        }
        let activity = lp.a.multiply(ray)
        for i in 0..<lp.m {
            if activity[i] > tolerance && lp.ru[i] < .infinity { return false }
            if activity[i] < -tolerance && lp.rl[i] > -.infinity { return false }
        }
        var slope = 0.0
        for j in 0..<lp.n { slope += lp.c[j] * ray[j] }
        return slope < -tolerance
    }

    /// The first `count` seeds whose certificate base the presolve reduces without recording a
    /// column of the base itself as improving forever (the open finding
    /// `noColumnOfAPlantedProblemIsRecordedAsImprovingForever`).
    private static func bases(_ count: Int) -> [(seed: UInt64, base: PlantedInstance)] {
        var kept: [(seed: UInt64, base: PlantedInstance)] = []
        var seed: UInt64 = 0
        while kept.count < count && seed < UInt64(4 * count) {
            let base = InstanceGenerator.certificateBase(seed)
            if Presolve.run(base.lp).unboundedColumn == nil { kept.append((seed, base)) }
            seed += 1
        }
        return kept
    }

    /// The warnings of a second solve for a certificate among `warnings`, by what the reduced
    /// problem ended as.
    private static func secondSolves(in warnings: [String]) -> [String] {
        ["infeasible", "unbounded", "infeasible or unbounded"].filter {
            warnings.contains(Simplex.certificateSolveWarning(reducedEnded: $0))
        }
    }

    /// PRE-18.4: 20 seeds of each plant, the interior point with its defaults (presolve,
    /// crossover-lite): the status is right, the ray of the crossover passes its check on
    /// the problem as given, and the warning of the second solve is there, once.
    @Test func theInteriorPointCertifiesOnTheOriginal() async throws {
        let bases = Self.bases(20)
        #expect(bases.count == 20)
        var statuses: [String: Int] = [:]
        var endings: [String: Int] = [:]
        var certified = (infeasible: 0, unbounded: 0)
        for (seed, base) in bases {
            let infeasible = InstanceGenerator.plantedInfeasible(base, seed: seed).lp
            let first = try await InteriorPoint().solve(infeasible)
            statuses["infeasible plant: \(first.status)", default: 0] += 1
            #expect(first.status == .infeasible, "seed \(seed): \(first.status)")
            let dualRay = first.crossover?.dualRay
            if let dualRay, dualRay.count == infeasible.m, Self.farkasGap(infeasible, dualRay) > 1e-9 { certified.infeasible += 1 }
            #expect(dualRay.map { $0.count == infeasible.m && Self.farkasGap(infeasible, $0) > 1e-9 } == true, "seed \(seed)")
            let firstSolves = Self.secondSolves(in: first.warnings)
            for ending in firstSolves { endings["infeasible plant, reduced ended \(ending)", default: 0] += 1 }
            #expect(firstSolves.count == 1, "seed \(seed): \(first.warnings)")

            let unbounded = InstanceGenerator.plantedUnbounded(base, seed: seed).lp
            let second = try await InteriorPoint().solve(unbounded)
            statuses["unbounded plant: \(second.status)", default: 0] += 1
            #expect(second.status == .unbounded, "seed \(seed): \(second.status)")
            let primalRay = second.crossover?.primalRay
            if let primalRay, primalRay.count == unbounded.n, Self.isImprovingRay(unbounded, primalRay) { certified.unbounded += 1 }
            #expect(primalRay.map { $0.count == unbounded.n && Self.isImprovingRay(unbounded, $0) } == true, "seed \(seed)")
            let secondSolves = Self.secondSolves(in: second.warnings)
            for ending in secondSolves { endings["unbounded plant, reduced ended \(ending)", default: 0] += 1 }
            #expect(secondSolves.count == 1, "seed \(seed): \(second.warnings)")
        }
        print(
            "PRE-18.4 interior point, 20 seeds of each plant: statuses \(statuses.sorted { $0.key < $1.key }); "
                + "certificates that pass: infeasible \(certified.infeasible), unbounded \(certified.unbounded); "
                + "second-solve warnings \(endings.sorted { $0.key < $1.key })")
    }
}
