import Testing
import ZTronLPCore
@testable import ZTronLPSimplex

// Found on the way while the test gaps of the review of STB-04.4 were closed (2026-12-08), on
// the models of `RoundingFloorWarningTests`: one row over columns that are fixed, which the only
// point inside the column bounds misses by the row's bound. They are not about the rounding
// floor warning. Kept failing on purpose until the owner decides the repair: each test is named
// by what should hold and fails on the code as it is; its other expectations show the situation
// and pass. The red run is
// `verification/implementation/handoff/redgreen-stb04/stb04.4-noticed-red.txt`.

@Suite struct LargeTermRowFindingTests {
    /// The same model, the same tolerances, and two statuses: "optimal" with presolve,
    /// "infeasible" without it. Presolve substitutes the fixed columns and accepts the row that
    /// is left empty within the tolerance times (1 + t), t the sum of the magnitudes it moved
    /// into the row's bound (`PresolveWorkspace.emptyRowViolation`); the engine, which gets the
    /// row as it is when presolve is off, refuses it. Two models: the one of the review's
    /// finding 1 at the default tolerances, and the large-term row missed by 1.5e-4 at a
    /// feasibility tolerance of 1e-16. What should hold: the status does not depend on presolve.
    @Test(arguments: bothMethods)
    func theStatusOfAModelDoesNotDependOnPresolve(_ method: Simplex.Method) async throws {
        var strict = Tolerances()
        strict.primalFeasibility = 1e-16
        let cases: [(name: String, lp: CompiledLP, tolerances: Tolerances)] = [
            (
                "10·x ≥ 10.00000105 with x fixed at 1, default tolerances",
                denseLP(c: [1], rows: [[10]], rl: [10.00000105], ru: [inf], xl: [1], xu: [1]), Tolerances()
            ),
            (
                "1e12·x − 1e12·y ≥ 1.5e-4 with x and y fixed at 1, tolerance 1e-16",
                RoundingFloorWarningTests.largeTermRow(lower: 1.5e-4), strict
            ),
        ]
        for (name, lp, tolerances) in cases {
            let with = try await Simplex(method, presolve: true, tolerances: tolerances).solve(lp)
            let without = try await Simplex(method, presolve: false, tolerances: tolerances).solve(lp)
            #expect(with.status == without.status, "\(name): \(with.status) with presolve, \(without.status) without")
        }
    }

    /// x and y are fixed at 1, so the basis is the logical column of the one row, the identity
    /// of order 1, and there is nothing to pivot on. At a feasibility tolerance of 1e-5 the row
    /// 1e12·x − 1e12·y ≥ 1e6 is accepted (it is allowed 1e-5 · 2e12 = 2e7), and the engine's
    /// refinement, which finds the row still missed at its tighter tolerances, adds the warning
    /// "… a violation … remains that pivoting at tighter tolerances could not remove: the
    /// problem is ill-conditioned" (`SimplexEngine.refine`). The violation remains because
    /// both columns are fixed. What should hold: such an answer is not said to be
    /// ill-conditioned.
    @Test(arguments: bothMethods)
    func aViolationThatNothingCanMoveIsNotBlamedOnConditioning(_ method: Simplex.Method) async throws {
        var lenient = Tolerances()
        lenient.primalFeasibility = 1e-5
        let lp = RoundingFloorWarningTests.largeTermRow(lower: 1e6)
        let analysis = try await Simplex(method, presolve: false, tolerances: lenient).solve(lp)
        #expect(analysis.status == .optimal, "\(analysis.status)")
        #expect(analysis.iterations == 0)
        // The basis is the row's logical column alone.
        #expect(analysis.basis.status.count == 3 && analysis.basis.status.last == .basic, "\(analysis.basis.status)")
        let blamed = analysis.warnings.filter { $0.contains("ill-conditioned") }
        #expect(blamed.isEmpty, "\(blamed)")
    }

    /// The same basis, the identity of order 1, at a feasibility tolerance of 1e-16, where the
    /// row 1e12·x − 1e12·y ≥ 5e-5 is accepted. The engine warns that "the optimal basis is
    /// ill-conditioned (condition estimate 1.0)": `warnIfIllConditioned` compares ten times the
    /// condition estimate times the machine epsilon with the tolerance, and below 2.2e-15 every
    /// basis exceeds it, the best conditioned one too. What should hold: a basis whose condition
    /// estimate is 1 is not said to be ill-conditioned.
    @Test(arguments: bothMethods)
    func aBasisWithAConditionEstimateOfOneIsNotCalledIllConditioned(_ method: Simplex.Method) async throws {
        var strict = Tolerances()
        strict.primalFeasibility = 1e-16
        let lp = RoundingFloorWarningTests.largeTermRow(lower: 5e-5)
        let analysis = try await Simplex(method, presolve: false, tolerances: strict).solve(lp)
        #expect(analysis.status == .optimal, "\(analysis.status)")
        #expect(analysis.iterations == 0)
        #expect(analysis.basis.status.count == 3 && analysis.basis.status.last == .basic, "\(analysis.basis.status)")
        let blamed = analysis.warnings.filter { $0.contains("ill-conditioned") }
        #expect(blamed.isEmpty, "\(blamed)")
    }
}
