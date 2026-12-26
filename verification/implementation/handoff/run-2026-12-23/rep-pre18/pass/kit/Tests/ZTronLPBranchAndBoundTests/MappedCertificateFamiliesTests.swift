// The families of this target whose pinned counts moved with the repair of the finding
// `aMappedCertificateThatPassesIsNotSolvedAgain` (group PRE-18, 2026-12-26), for the default solves, with the
// counts of today. A claim that its mapped ray proves is no longer replaced by the claim of a second solve, so the
// later steps run on other claims, fewer rays come from a basis and fewer iterations are made. Compared solve by
// solve with the code before the repair (5,124 solves, both simplex methods): no status and no objective moved,
// no claim lost its proof, and one that said that it was not proved is (9557, the dual method).

import Testing
@testable import ZTronLPCore
@testable import ZTronLPSimplex
import ZTronLPTestSupport

@Suite struct MappedCertificateFamiliesTests {
    private static func isSolvedAgain(_ answer: SimplexAnalysis) -> Bool {
        answer.warnings.contains { $0.contains("presolve used rules whose rays are not mapped back") }
    }

    /// The 1,500 models of nearly parallel rows: every "unbounded" has a proof or says that it has none, and the
    /// statuses are as they were. In place of the primal method's counts with presolve in
    /// `UnboundedByAToleranceRayFamiliesTests.noUnboundedAnswerIsWithoutAProofAndWithoutAWord(_:_:)` ([40, 14, 1]:
    /// on 952 the mapped ray is in whole numbers, and on 293 no later run is needed for one) and in
    /// `LeftOutColumnsFamiliesTests.noModelThatTheStepReachesIsCalledInfeasible(_:)` ([13, 25, 6]: on 908 the
    /// mapped certificate leaves nothing out but rounding, and no better one is looked for).
    @Test(arguments: [Simplex.Method.dual, .primal])
    func theNearlyParallelModelsKeepTheirAnswersAndProofs(_ method: Simplex.Method) async throws {
        var statuses = [0, 0, 0, 0], claims = [0, 0, 0], steps = [0, 0, 0], twice = 0
        for seed in UInt64(0)..<1500 {
            let lp = ReviewPRE14GroupFamilies.lp(seed)
            let strategy = Simplex(method)
            let answer = try await strategy.solve(lp)
            if Self.isSolvedAgain(answer) { twice += 1 }
            switch answer.status {
            case .optimal: statuses[0] += 1
            case .infeasible: statuses[1] += 1
            case .unbounded: statuses[2] += 1
            default: statuses[3] += 1
            }
            if answer.warnings.contains(Simplex.pointPastTheCertificateWarning) {
                steps[0] += 1
            } else if answer.warnings.contains(Simplex.betterCertificateWarning) {
                steps[1] += 1
            } else if answer.warnings.contains(where: { $0.hasSuffix("the answer is as it was, and is not proved") }) {
                steps[2] += 1
            }
            guard answer.status == .unbounded else { continue }
            let ray = answer.primalRay ?? []
            let isWhole = lp.wholeRay(near: ray) != nil
            let isProved = isWhole || strategy.hasRayWithNoTolerance(beside: ray, from: answer.basis, on: lp)
            switch UnboundedByAToleranceRayFamiliesTests.way(answer.warnings) {
            case .laterRay: claims[2] += 1
            case .nothing:
                claims[isWhole ? 0 : 1] += 1
                #expect(isProved, "seed \(seed): \(ray)")
            case .left: #expect(!isProved, "seed \(seed)")
            default: Issue.record("seed \(seed): \(answer.warnings)")
            }
        }
        let isDual = method == .dual
        #expect(statuses == (isDual ? [585, 835, 77, 3] : [586, 835, 77, 2]), "\(statuses)")
        #expect(claims == (isDual ? [42, 13, 1] : [42, 13, 0]), "\(claims)")
        #expect(steps == (isDual ? [12, 12, 7] : [13, 24, 6]), "\(steps)")
        // 214 and 215 before the repair.
        #expect(twice == 134, "\(twice)")
    }

    /// The models beyond them, on which the point of an "unbounded" was refused. In place of the counts with
    /// presolve in `UnboundedPointFamiliesTests.theFurtherModelsHaveAProvedAnswerOrSayThatTheyHaveNone(_:_:)`
    /// ([7, 9, 0, 3, 16] and [7, 9, 0, 3, 15]): on 17846 the presolved run has a point that the checker accepts and
    /// a ray in whole numbers, where the second solve's point had to be replaced, and on 9557 the dual method's
    /// claim is proved, where the second solve's was not.
    @Test(arguments: [Simplex.Method.dual, .primal])
    func theFurtherModelsHaveAProvedAnswerOrSayThatTheyHaveNone(_ method: Simplex.Method) async throws {
        typealias Further = UnboundedPointFamiliesTests
        var ways = [0, 0, 0, 0, 0]
        for seed in Further.unbounded + Further.behindTheRay.keys.sorted() + Further.withoutAPoint + Further.left {
            let lp = ReviewPRE14GroupFamilies.lp(seed)
            let strategy = Simplex(method)
            let answer = try await strategy.solve(lp)
            let said = Further.ways(answer)
            ways = zip(ways, said).map { $0 + $1 }
            let miss = answer.primal.map { WithinTheCheckFamiliesTests.miss($0, lp) } ?? .infinity
            let ray = answer.primalRay ?? []
            let what = "seed \(seed): \(answer.status), \(miss) \(ray) \(answer.warnings)"
            if said == [0, 0, 0, 0, 0] {
                #expect(answer.status != .unbounded || miss <= 1, "\(what)")
            } else if Further.unbounded.contains(seed) {
                #expect(answer.status == .unbounded && miss <= 1 && lp.wholeRay(near: ray) == ray, "\(what)")
            } else if let optimum = Further.behindTheRay[seed] {
                #expect(Further.isProvedOptimal(answer, optimum, on: lp), "\(what)")
            } else if Further.withoutAPoint.contains(seed) {
                let proof = try #require(answer.dualRay, "\(what)")
                #expect(answer.status == .infeasible && proof.count == lp.m, "\(what)")
                #expect(Simplex.proofThatNonePasses(proof, on: lp, exactZeros: true) == proof, "\(what)")
            } else {
                #expect(answer.status == .unbounded && said == [0, 0, 0, 0, 1], "\(what)")
            }
            guard seed == 17846 || (seed == 9557 && method == .dual) else { continue }
            #expect(answer.status == .unbounded && miss <= 1 && !Self.isSolvedAgain(answer), "\(what)")
            #expect(
                lp.wholeRay(near: ray) != nil || strategy.hasRayWithNoTolerance(beside: ray, from: answer.basis, on: lp),
                "\(what)")
        }
        #expect(ways == [6, 9, 0, 3, 15], "\(ways)")
    }

    /// 1,000 unbounded models typed in decimals: each is proved, as it was, and 758 solves in 1,000 were made twice.
    /// In place of the counts with presolve in
    /// `UnboundedByAToleranceRayFamiliesTests.modelsTypedInDecimalsAreProvedUnbounded(_:_:)` (274 and 286 rays in
    /// whole numbers, 3,826 and 3,134 iterations).
    @Test(arguments: [Simplex.Method.dual, .primal])
    func modelsTypedInDecimalsAreProvedUnboundedInOneSolve(_ method: Simplex.Method) async throws {
        var whole = 0, later: [UInt64] = [], iterations = 0, twice = 0
        for seed in UInt64(0)..<1000 {
            let lp = UnboundedByAToleranceRayFamiliesTests.typed(seed)
            let answer = try await Simplex(method).solve(lp)
            let way = UnboundedByAToleranceRayFamiliesTests.way(answer.warnings)
            #expect(answer.status == .unbounded && (way == .nothing || way == .laterRay), "seed \(seed): \(answer.warnings)")
            #expect(WithinTheCheckFamiliesTests.miss(answer.primal ?? [], lp) <= 1, "seed \(seed)")
            if way == .laterRay { later.append(seed) }
            if lp.wholeRay(near: answer.primalRay ?? []) != nil { whole += 1 }
            if Self.isSolvedAgain(answer) { twice += 1 }
            iterations += answer.iterations
        }
        let isDual = method == .dual
        #expect(later == [286], "\(later)")
        #expect(whole == (isDual ? 374 : 375), "\(whole)")
        #expect(iterations == (isDual ? 3187 : 2201), "\(iterations)")
        #expect(twice == (isDual ? 6 : 4), "\(twice)")
    }

    /// The same with 30 to 80 columns and 20 to 60 rows: all twenty were solved twice, none is. In place of the
    /// counts with presolve in
    /// `UnboundedByAToleranceRayFamiliesTests.largerModelsTypedInDecimalsAreProvedUnboundedToo(_:_:)`, which expects
    /// at most 3 rays in whole numbers.
    @Test(arguments: [Simplex.Method.dual, .primal])
    func largerModelsTypedInDecimalsAreProvedUnboundedInOneSolve(_ method: Simplex.Method) async throws {
        var whole = 0
        for seed in UInt64(0)..<20 {
            let lp = UnboundedByAToleranceRayFamiliesTests.typed(seed, columns: 30...80, rows: 20...60, filled: 0.15)
            let answer = try await Simplex(method).solve(lp)
            #expect(answer.status == .unbounded && !Self.isSolvedAgain(answer), "seed \(seed): \(answer.warnings)")
            #expect(UnboundedByAToleranceRayFamiliesTests.way(answer.warnings) == .nothing, "seed \(seed)")
            if lp.wholeRay(near: answer.primalRay ?? []) != nil { whole += 1 }
        }
        #expect(whole == 6, "\(whole)")
    }
}
