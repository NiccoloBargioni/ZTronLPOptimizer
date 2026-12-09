import Testing
import ZTronLPCore
import ZTronLPNumerics
@testable import ZTronLPSimplex

// Findings B2-01 and A2-03: the refinement pass refactorizes the optimal basis, the
// factorization refuses it, `refactorize` puts other columns in its place, and the run
// answers `.optimal` at the vertex of the replacement.

/// A dense LU basis whose behaviour a test stages by refactorization count, to put the engine
/// where unscaled sparse QR and dense LU put it on badly scaled data:
/// - it never reports a fresh factorization, so the method ends on "updated" factors (after
///   its eight verifications) and the refinement pass refactorizes at entry;
/// - refactorization number `rejectAt` is refused as singular, naming position 0 and row 0
///   (`naming`, dense LU's way) or nothing (sparse QR's way);
/// - from refactorization number `skewFrom` on, every solve with B is off by `skew` in its
///   first component: a fresh factorization that does not give the vertex.
struct StagedBasis: BasisFactorization {
    var inner = DenseLUBasis()
    /// Refactorizations asked for so far, refused ones included.
    var calls = 0
    var rejectAt = Int.max
    var naming = false
    var skewFrom = Int.max
    var skew = 0.0

    mutating func refactor(basic: [Int32], lp: CompiledLP) throws(NumericalError) {
        calls += 1
        if calls == rejectAt {
            if naming { throw NumericalError.singular(positions: [0], rows: [0]) }
            throw NumericalError.singular(positions: [], rows: [])
        }
        try inner.refactor(basic: basic, lp: lp)
    }

    func ftran(_ rhs: inout [Double]) {
        inner.ftran(&rhs)
        if calls >= skewFrom, !rhs.isEmpty { rhs[0] += skew }
    }

    func btran(_ rhs: inout [Double]) { inner.btran(&rhs) }

    mutating func update(alpha: [Double], leaving r: Int) throws(NumericalError) {
        try inner.update(alpha: alpha, leaving: r)
    }

    var updatesSinceRefactor: Int { Swift.max(1, inner.updatesSinceRefactor) }
    var needsRefactor: Bool { inner.needsRefactor }
    func conditionEstimate() -> Double? { nil }
}

/// Minimize c·(x₁ + x₂) with x₁ + 2x₂ ≥ 4, 3x₁ + x₂ ≥ 6, x ≥ 0. The vertices are (1.6, 1.2),
/// (0, 6) and (4, 0), worth 2.8c, 6c and 4c: the optimum is (1.6, 1.2), with both columns
/// basic and row duals (0.4c, 0.2c). The all-logical start x = (0, 0) violates both rows.
func stagedLP(costScale: Double = 1) -> CompiledLP {
    denseLP(c: [costScale, costScale], rows: [[1, 2], [3, 1]], rl: [4, 6], ru: [inf, inf])
}

/// One unlimited primal run of the engine on `lp`, unscaled and without presolve, on `basis`.
/// Returns the outcome and the number of refactorizations the engine asked for.
func runStaged(
    _ lp: CompiledLP, _ basis: StagedBasis, configure: (inout SimplexEngine) -> Void = { _ in }
) async throws -> (outcome: SimplexOutcome, calls: Int) {
    let strategy = Simplex(.primal, perturbation: .off, presolve: false, scaling: .none)
    var engine = SimplexEngine(lp: Scaler.scale(lp, mode: .none), strategy: strategy, factorization: basis)
    configure(&engine)
    var gate = WorkGate(deadline: .none)
    let outcome = try await engine.run(
        method: .primal, warmStart: .none, cutoff: nil, iterationLimit: nil, gate: &gate)
    return (outcome, (engine.factor as? StagedBasis)?.calls ?? -1)
}

/// The outcome is the reference's answer, iterate for iterate, and says why the pass did not
/// replace it.
func expectUpdatedAnswer(_ outcome: SimplexOutcome, _ reference: SimplexOutcome, warning: String) {
    #expect(outcome.status == .optimal, "\(outcome.status)")
    #expect(outcome.x == reference.x, "x = \(outcome.x)")
    #expect(outcome.basis == reference.basis)
    #expect(outcome.warnings.contains { $0.contains(warning) }, "\(outcome.warnings)")
}

@Suite struct RefinementBasisSwapTests {
    /// Seed, dimensions and planted optimum of the two instances finding B2-01 names (hard
    /// family, limits 60 × 80).
    static let findings: [(seed: UInt64, m: Int, n: Int, optimum: Double)] = [
        (5067, 56, 67, -90497620.27), (5069, 52, 17, 106374769),
    ]

    /// `.optimal` is a claim about the point on the problem as given; anything else the run
    /// may say here is a numerical failure with a warning.
    static func expectHonest(_ analysis: SimplexAnalysis, _ planted: ProbePlanted) {
        switch analysis.status {
        case .optimal:
            guard let x = analysis.primal, let objective = analysis.objectiveValue else {
                Issue.record("optimal without a point")
                return
            }
            #expect(x.allSatisfy { $0.isFinite })
            let violation = planted.lp.maxViolation(at: x)
            #expect(
                violation.bounds <= 1e-6 && violation.rows <= 1e-2,
                "bounds violated by \(violation.bounds), rows by \(violation.rows)")
            #expect(
                abs(objective - planted.opt) <= 1e-6 * abs(planted.opt),
                "objective \(objective), planted optimum \(planted.opt)")
        case .numericalFailure:
            #expect(!analysis.warnings.isEmpty)
        default:
            Issue.record("unexpected status \(analysis.status)")
        }
    }

    @Test(arguments: [0, 1])
    func theFindingsProblemsAreNotAnsweredAtTheirStartingPoint(_ index: Int) async throws {
        let finding = Self.findings[index]
        let planted = probeInstance(finding.seed, 60, 80, hard: true)
        #expect(planted.m == finding.m && planted.n == finding.n, "\(planted.m) × \(planted.n)")
        #expect(abs(planted.opt - finding.optimum) <= 1, "planted optimum \(planted.opt)")
        let strategy = Simplex(
            .primal, factorization: .sparseQR, perturbation: .off, presolve: false, scaling: .none)
        let analysis = try await strategy.solve(planted.lp)
        Self.expectHonest(analysis, planted)
    }

    /// The first refactorization of the pass is refused. The pass's own pivot budget is 0, so
    /// that it cannot find the optimum again from the replacement.
    @Test(arguments: [false, true])
    func aBasisReplacedInsideThePassDoesNotBecomeTheAnswer(_ naming: Bool) async throws {
        let lp = stagedLP()
        let reference = try await runStaged(lp, StagedBasis()) { $0.faults.skipRefinement = true }
        try #require(reference.outcome.status == .optimal)
        #expect(abs(reference.outcome.x[0] - 1.6) <= 1e-12 && abs(reference.outcome.x[1] - 1.2) <= 1e-12)
        var staged = StagedBasis()
        staged.rejectAt = reference.calls + 1
        staged.naming = naming
        let swapped = try await runStaged(lp, staged) { $0.faults.refinementIterationLimit = 0 }
        #expect(swapped.calls > reference.calls, "the pass refactorized: \(swapped.calls) after \(reference.calls)")
        expectUpdatedAnswer(swapped.outcome, reference.outcome, warning: "could not be factored afresh")
    }

    /// Control: a basis the factorization accepts is recomputed and found optimal at the
    /// tighter tolerances; the pass changes nothing and says nothing.
    @Test func aBasisTheFactorizationAcceptsIsLookedAtAsBefore() async throws {
        let lp = stagedLP()
        let reference = try await runStaged(lp, StagedBasis()) { $0.faults.skipRefinement = true }
        let refined = try await runStaged(lp, StagedBasis())
        #expect(refined.outcome.status == .optimal)
        // Two: the double never reports a fresh factorization, so after the one at the start of
        // the pass the residual loop factors the same basis once more before it solves (the fix
        // cycle of the closing review of group STB-04, A2).
        #expect(refined.calls == reference.calls + 2, "one refactorization at the start of the pass, one before the loop")
        #expect(refined.outcome.basis == reference.outcome.basis)
        for j in 0..<2 { #expect(abs(refined.outcome.x[j] - reference.outcome.x[j]) <= 1e-12) }
        #expect(refined.outcome.warnings.isEmpty, "\(refined.outcome.warnings)")
    }
}

@Suite struct AnswerCheckTests {
    @Test func theCheckMeasuresRowsBoundsAndReducedCostsFromTheIterates() async throws {
        let strategy = Simplex(.primal, perturbation: .off, presolve: false, scaling: .none)
        var engine = SimplexEngine(
            lp: Scaler.scale(stagedLP(), mode: .none), strategy: strategy,
            factorization: strategy.makeFactorization(rows: 2))
        var gate = WorkGate(deadline: .none)
        let outcome = try await engine.run(
            method: .primal, warmStart: .none, cutoff: nil, iterationLimit: nil, gate: &gate)
        try #require(outcome.status == .optimal)
        let clean = engine.answerCheck()
        #expect(clean.holds && clean.primal <= 1e-12 && clean.dual <= 1e-12, "\(clean)")

        // `SimplexEngine` is noncopyable: each case perturbs the one engine and restores it.
        // x₁ = 1.1: the rows hold 3.5 against 4 and 4.5 against 6.
        let x0 = engine.x[0]
        engine.x[0] -= 0.5
        let short = engine.answerCheck()
        #expect(!short.holds && abs(short.primal - 1.5) <= 1e-12 && short.dual <= 1e-12, "\(short)")
        engine.x[0] = x0

        // y₁ = 0.65: the reduced costs of the basic columns become −0.25 and −0.5.
        let y0 = engine.y[0]
        engine.y[0] += 0.25
        let wrong = engine.answerCheck()
        #expect(!wrong.holds && abs(wrong.dual - 0.5) <= 1e-12 && wrong.primal <= 1e-12, "\(wrong)")
        engine.y[0] = y0

        engine.x[1] = .nan
        let nan = engine.answerCheck()
        #expect(!nan.holds && nan.primal == .infinity && nan.dual == .infinity)
    }
}

extension RefinementBasisSwapTests {
    /// When the method's answer does not pass the check either, nothing is established.
    @Test(arguments: [false, true])
    func aReplacedBasisWhoseAnswerFailsTheCheckIsANumericalFailure(_ naming: Bool) async throws {
        let lp = stagedLP()
        let reference = try await runStaged(lp, StagedBasis()) { $0.faults.skipRefinement = true }
        var staged = StagedBasis()
        staged.rejectAt = reference.calls + 1
        staged.naming = naming
        let result = try await runStaged(lp, staged) { $0.faults.rejectedAnswers = 1 }
        guard case .numericalFailure(let reason) = result.outcome.status else {
            Issue.record("status \(result.outcome.status)")
            return
        }
        #expect(reason.contains("could not be factored afresh") && reason.contains("not an optimal point"))
        #expect(result.outcome.warnings.contains(reason))
        #expect(!result.outcome.primalFeasible)
    }
}
