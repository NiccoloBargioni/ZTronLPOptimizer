// "Infeasible" that no certificate proves: a solve that concludes it goes on from there, and what it may
// answer (`Simplex.pastTheCertificate`; the repair of the finding
// `aProblemWhosePointNeedsAllOfThreeNearMultiplesIsAnswered`). How many of the 400 seeded near multiples it
// answers is pinned in `DefaultLeavesNearMultiplesTests`, and how many of the 1,500 models of nearly parallel
// rows in `LeftOutColumnsFamiliesTests` of the search's target.

import Testing
@testable import ZTronLPCore
import ZTronLPNumerics
@testable import ZTronLPSimplex
import ZTronLPTestSupport

@Suite struct UnprovenClaimTests {
    static let inf = Double.infinity

    /// Models 828, 1272 and 1444 of the nearly parallel rows, with the optimum in exact arithmetic on the numbers
    /// as stored. The optimal points have no entry beyond 4,000.
    static let withAPoint: [(lp: CompiledLP, optimum: Double)] = [
        (
            denseLP(
                c: [1, 0, -1],
                rows: [[-2, 1000.0000000000002, -2], [-2000, 1_000_000.00005, -2000], [-2000.0000001, 1_000_000, -2000]],
                rl: [-9e-08, 4.9999999999999996e-05, 0], ru: [inf, 4.9999999999999996e-05, 0], xl: [0, -10000, 0],
                xu: [10, 10000, inf]), -499.99968521316794
        ),
        (
            denseLP(
                c: [0.5, 0.5], rows: [[0.6999999999369999, 0.5], [0.0007000000000000001, 0.0005]],
                rl: [1000.00000009, -inf], ru: [inf, 1.00000000015], xl: [0, -10000], xu: [inf, 10000]),
            809.5242486344259
        ),
        (
            denseLP(
                c: [0, 1], rows: [[3, 0.5], [3, 0.500000000025], [0.8999999999999999, 0.15]],
                rl: [1.00000005, 0.99999995, 0.3], ru: [1.00000005, inf, inf], xl: [0, -10000], xu: [inf, 10000]),
            -3999.9996669331204
        ),
    ]

    /// Models 149, 337 and 1481 of the same family, which have no point in exact arithmetic.
    static let withoutAPoint: [CompiledLP] = [
        denseLP(
            c: [0.5, 1, 0.5], rows: [[3, 0.7, 1000], [-3, -0.7, -1000], [6, 1.40000000007, 2000]],
            rl: [999.99999991, -999.99999985, 1999.999998], ru: [1000.00000001, inf, 1999.999998],
            xl: [0, -inf, -10000], xu: [10, inf, 10000]),
        denseLP(
            c: [1, 0], rows: [[-1.5, -0.5], [-3, -1], [9, 3], [-1.500000000075, -0.5]],
            rl: [-0.499999925, -0.9999997, 3.00000045, -0.62499985], ru: [-0.499999925, inf, 3.75000045, -0.49999985],
            xl: [-10000, -inf], xu: [10000, inf]),
        denseLP(
            c: [-1, 0], rows: [[-20.99999999811, -3.5], [3, 0.5], [3, 0.5]],
            rl: [20.999999650000003, -5.00000009, -4.99999985], ru: [34.99999965, -4.99999999, -2.99999985],
            xl: [0, -10000], xu: [inf, 10000]),
    ]

    /// How many of the step's three warnings `answer` carries: it has the optimum or the ray of the run past the
    /// claim, it has that run's proof, it is the failure it was.
    static func warnings(_ answer: SimplexAnalysis) -> [Int] {
        let stands = Simplex.notPastTheClaimWarning(runEnded: "|").split(separator: "|").map(String.init)
        return [
            answer.warnings.filter { $0 == Simplex.pointPastTheClaimWarning }.count,
            answer.warnings.filter { $0 == Simplex.proofPastTheClaimWarning }.count,
            answer.warnings.filter { $0.hasPrefix(stands[0]) && $0.hasSuffix(stands[1]) }.count,
        ]
    }

    static func twin(of lp: CompiledLP, flip: Bool) -> CompiledLP {
        CompiledLP(a: lp.a, c: lp.c, sense: flip ? .maximize : .minimize, xl: lp.xl, xu: lp.xu, rl: lp.rl, ru: lp.ru)
    }

    /// The defect, by either method, with presolve and without: each model has the optimum of exact arithmetic,
    /// at a point that the checker accepts and a basis that holds with no tolerance, and a warning that
    /// says how it was found. Before, the failure `uncertifiedInfeasibility`.
    @Test(arguments: 0..<3, [Simplex.Method.dual, .primal])
    func theOptimumPastAClaimThatNothingProves(_ k: Int, _ method: Simplex.Method) async throws {
        let (lp, exact) = Self.withAPoint[k]
        for presolve in [true, false] {
            for flip in [false, true] {
                let problem = Self.twin(of: lp, flip: flip)
                let answer = try await Simplex(method, presolve: presolve).solve(problem, context: SolveContext())
                try #require(answer.status == .optimal, "\(answer.status)")
                let objective = try #require(answer.objectiveValue), x = try #require(answer.primal)
                #expect(abs(objective - (flip ? -exact : exact)) <= 1e-9 * abs(exact), "\(objective)")
                #expect(answer.dualRay == nil && answer.primalRay == nil && WithinTheCheckTests.miss(x, problem) <= 1e-3)
                let scaled = Scaler.scale(problem, mode: Simplex().scaling)
                #expect(Simplex().holdsWithNoTolerance(answer.basis, on: scaled, isOptimal: true))
                #expect(Self.warnings(answer) == [1, 0, 0] && LeftOutColumnsTests.warnings(answer) == [0, 0, 0])
            }
        }
    }

    /// Of a model without a point the run past the claim can find the proof that was missing: the answer is
    /// "infeasible" with a certificate that proves it with nothing left out. Before, the same failure.
    @Test(arguments: 0..<3, [Simplex.Method.dual, .primal])
    func aClaimThatTheRunPastItProvesIsInfeasible(_ k: Int, _ method: Simplex.Method) async throws {
        let lp = Self.withoutAPoint[k]
        for presolve in [true, false] {
            for flip in [false, true] {
                let problem = Self.twin(of: lp, flip: flip)
                let answer = try await Simplex(method, presolve: presolve).solve(problem, context: SolveContext())
                try #require(answer.status == .infeasible, "\(answer.status)")
                let ray = try #require(answer.dualRay)
                #expect(problem.farkasCheck(ray).certifies)
                let shown = Simplex.withTheBoundsThatRowsShow(problem)
                #expect(Simplex.provesWithNothingLeftOut(ray, thatNoPointHolds: shown))
                #expect(answer.objectiveValue == nil && answer.primalRay == nil)
                #expect(Self.warnings(answer) == [0, 1, 0] && LeftOutColumnsTests.warnings(answer) == [0, 0, 0])
            }
        }
    }

    /// The model of `RowSideRoundingTests.thePassDoesNotProveWhatNeitherMethodCould`, which asked for no
    /// "infeasible" on it until 2026-12-25. The claim of the method has no proof there, and that of the pass on
    /// the moved sides is not used; the run past them finds a proof that leaves nothing out, and the claim is
    /// true: rows 2 and 3 together ask 4.5e-11·x = −9e-8, and x ≥ 0. HiGHS 1.16.1 says "Infeasible" by default.
    /// The point that misses each row by 4.5e-8 is no point of the model.
    @Test(arguments: [Simplex.Method.dual, .primal], [false, true])
    func aProofThatNeitherMethodHadIsFoundPastTheClaim(_ method: Simplex.Method, _ presolve: Bool) async throws {
        let lp = denseLP(
            c: [1, -1, 1], rows: [[0.0005, 9.9999999991e-05, -0.002], [0.499999999955, 0.1, -2], [-0.5, -0.1, 2]],
            rl: [0.00099999985, 1, -0.99999991], ru: [0.00099999985, 1, -0.99999991], xl: [0, 0, -1e4],
            xu: [10, Self.inf, 1e4])
        let answer = try await Simplex(method, presolve: presolve).solve(lp, context: SolveContext())
        #expect(answer.status == .infeasible && Self.warnings(answer) == [0, 1, 0], "\(answer.status)")
        #expect(answer.warnings.contains(Simplex.claimIsWithinRoundingWarning), "\(answer.warnings)")
        let ray = try #require(answer.dualRay)
        #expect(Simplex.provesWithNothingLeftOut(ray, thatNoPointHolds: Simplex.withTheBoundsThatRowsShow(lp)))
    }

    /// Where the run past the claim shows neither, the answer is the failure it was, word for word, and says
    /// how that run ended: problems 254 and 387 of the seeded near multiples, which have a point.
    @Test(arguments: [254, 387] as [UInt64], [Simplex.Method.dual, .primal])
    func aFailureStaysWordForWord(_ seed: UInt64, _ method: Simplex.Method) async throws {
        let lp = SeededNearMultiples.problem(seed).lp
        for presolve in [true, false] {
            let answer = try await Simplex(method, presolve: presolve).solve(lp, context: SolveContext())
            #expect(
                answer.status
                    == .numericalFailure(
                        "infeasibility was concluded, but no dual ray proves it (CompiledLP.farkasCheck): the problem is "
                            + "ill-conditioned or badly scaled, and its status is not established"), "\(answer.status)")
            #expect(Self.warnings(answer) == [0, 0, 1], "\(answer.warnings)")
            #expect(answer.objectiveValue == nil && answer.dualRay == nil && answer.primalRay == nil)
        }
    }

    /// Healthy input is not touched: 1,000 seeded models in small whole numbers written around a point, and the
    /// same with one more row that contradicts the first. None fails, none is called what it is not, and no
    /// solve goes on from a claim: neither of the step's sets of warnings is there.
    @Test func noHealthyModelGoesOnFromAClaim() async throws {
        var rng = SeededGenerator(seed: 1272)
        var counts = [0, 0, 0]
        for k in 0..<1000 {
            let n = rng.integer(in: 1...7), m = rng.integer(in: 1...7)
            let x = (0..<n).map { _ in rng.integer(in: 0...5) }
            var a = (0..<m).map { _ in (0..<n).map { _ in rng.integer(in: 0...2) == 0 ? 0 : rng.integer(in: -9...9) } }
            a[0][0] = 1
            let activity = a.map { row in zip(row, x).reduce(0) { $0 + $1.0 * $1.1 } }
            var rl = activity.map { k % 3 == 0 ? Double($0) : -Self.inf }
            var ru = activity.map { Double($0 + (k % 3 == 0 ? 0 : rng.integer(in: 0...2))) }
            let c = x.map { _ in Double(rng.integer(in: -4...4)) }
            let method: Simplex.Method = k % 4 < 2 ? .dual : .primal
            for contradicts in [false, true] {
                if contradicts {
                    a.append(a[0].map { 2 * $0 })
                    rl.append(2 * ru[0] + 1)
                    ru.append(Self.inf)
                }
                let lp = denseLP(
                    c: c, rows: a.map { $0.map(Double.init) }, rl: rl, ru: ru, xl: x.map { _ in 0 },
                    xu: x.map { _ in k % 5 == 0 ? Self.inf : 10 })
                let answer = try await Simplex(method, presolve: k % 2 == 0).solve(lp, context: SolveContext())
                switch answer.status {
                case .optimal: counts[0] += 1
                case .unbounded: counts[1] += 1
                case .infeasible: counts[2] += 1
                default: break
                }
                #expect((answer.status == .infeasible) == contradicts, "\(k): \(answer.status)")
                #expect(Self.warnings(answer) + LeftOutColumnsTests.warnings(answer) == [0, 0, 0, 0, 0, 0], "\(k)")
            }
        }
        #expect(counts[0] + counts[1] == 1000 && counts[1] >= 10 && counts[2] == 1000, "\(counts)")
    }

    /// The step by itself, on the failure of a solve of the model with the optimum 809.52. Under a deadline that
    /// has passed the failure stands, with what the run ended as; one of another reason, and one on a
    /// problem that carries scale factors, comes back word for word.
    @Test func theFailureStandsWhereTheStepCannotRun() async throws {
        let (lp, exact) = Self.withAPoint[1]
        func failure(_ reason: String) -> SimplexAnalysis {
            SimplexAnalysis(
                base: SolveRecord(status: .numericalFailure(reason), seconds: 0, warnings: ["first"]), method: .dual,
                basis: Basis.allLogical(for: lp), iterations: 7, phase1Iterations: 5, refactorizations: 3, degeneracy: 0,
                primalRay: nil, dualRay: nil)
        }
        func step(_ answer: SimplexAnalysis, _ problem: CompiledLP, seconds: Double) async throws -> SimplexAnalysis {
            try await Simplex().pastTheCertificate(
                answer, on: problem, context: SolveContext(), sink: EventSink(nil), started: Deadline.now,
                deadline: Deadline.after(seconds: seconds))
        }
        let found = try await step(failure(Simplex.uncertifiedInfeasibility), lp, seconds: 60)
        #expect(found.status == .optimal && abs((found.objectiveValue ?? 0) - exact) <= 1e-6, "\(found.status)")
        #expect(found.warnings.first == "first" && found.iterations > 7 && found.refactorizations > 3)

        let stopped = try await step(failure(Simplex.uncertifiedInfeasibility), lp, seconds: 0)
        #expect(stopped.status == .numericalFailure(Simplex.uncertifiedInfeasibility) && Self.warnings(stopped) == [0, 0, 1])
        #expect(stopped.warnings.contains { $0.contains("that run ended on a stop signal") }, "\(stopped.warnings)")

        let other = try await step(failure(Simplex.unverifiedRay), lp, seconds: 60)
        #expect(other.status == .numericalFailure(Simplex.unverifiedRay) && other.warnings == ["first"])
        let scaled = Scaler.scale(lp, mode: .geometricEquilibration)
        let same = try await step(failure(Simplex.uncertifiedInfeasibility), scaled, seconds: 60)
        #expect(scaled.scaling != nil && same.warnings == ["first"] && same.iterations == 7)
    }
}
