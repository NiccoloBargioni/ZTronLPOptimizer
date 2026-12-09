import Testing
import ZTronLPCore
import ZTronLPSimplex

// A finding beside step STB-01.5 of specification v0.2, older than the group STB-01: the same
// test is red on the tree before the group
// (`verification/implementation/handoff/redgreen-stb01/stb01.5-red-run-before-the-group.txt`).
// It was met while the unbounded claims of `UnboundedClaimTests` were measured with scaling
// off, on the same model at a larger coefficient. Nothing was repaired: an "optimal" claim and
// its checks are §4.2 and §4.3 (STB-02, STB-03), and the place is the primal loop
// (`SimplexEngine+Primal.swift`), which no step of STB-01 touches.
//
// A finding is a test that fails on the code as it stands: its assertion is in a function of
// its own and the test runs it under `withKnownIssue`, which fails in turn once it passes.

@Suite struct UnenterableColumnTests {
    /// min −x with x, y ≥ 0 and `e·x + y = 1`: the optimum is −1/e, at (1/e, 0), and (0, 1) is
    /// a feasible point with the objective 0 (`m7g_reduced_optimum` and the fourth part of
    /// `m7a_optimum` in section M of `verification/lean/RayCheck.lean`: the problem P7 without
    /// its first row).
    static func model(_ e: Double) -> CompiledLP {
        denseLP(c: [-1, 0], rows: [[e, 1]], rl: [1], ru: [1])
    }

    /// An answer that says "optimal" names the optimum.
    static func anOptimalAnswerIsTheOptimum(_ analysis: SimplexAnalysis, _ e: Double, _ label: String) {
        guard analysis.status == .optimal else { return }
        let objective = analysis.objectiveValue ?? .nan
        #expect(abs(objective + 1 / e) <= 1e-6 / e, "\(label): objective \(objective), the optimum is \(-1 / e)")
    }

    /// With the default scaling the engine solves the model at every coefficient, and with
    /// scaling off wherever the pivot on `e` is one it takes (above 1e-11).
    @Test(arguments: bothMethods)
    func aPivotTheEngineTakesGivesTheOptimum(_ method: Simplex.Method) async throws {
        for e in [1e-6, 5e-11, 5e-12, 2e-12] {
            for presolve in [true, false] {
                let analysis = try await Simplex(method, presolve: presolve).solve(Self.model(e))
                #expect(analysis.status == .optimal, "e \(e), presolve \(presolve): \(analysis.status)")
                Self.anOptimalAnswerIsTheOptimum(analysis, e, "e \(e), presolve \(presolve)")
            }
        }
        for e in [1e-6, 5e-11, 2e-11] {
            let analysis = try await Simplex(method, presolve: false, scaling: .none).solve(Self.model(e))
            #expect(analysis.status == .optimal, "e \(e), no scaling: \(analysis.status)")
            Self.anOptimalAnswerIsTheOptimum(analysis, e, "e \(e), no scaling")
        }
    }

    /// The finding. With scaling off and `e` between the two thresholds of the primal loop
    /// (the ratio test reads an entry above 1e-12, the pivot step refuses one below 1e-11),
    /// the only column that improves the objective may not enter: it is set aside, no other
    /// candidate is left, and the loop returns "optimal". The answer is `.optimal` with the
    /// objective 0 at (0, 1), with no warning, where the optimum is −2e11 (e = 5e-12) or
    /// −5e11 (e = 2e-12); the reduced cost of x at that point is −1. Both methods, presolve on
    /// and off. (At and below 1e-12 the ratio test reads no entry and the same run ends
    /// "unbounded": `UnboundedClaimTests`, `findingF2AToleratedCrossingIsAnEnginesOwnClaim`.)
    @Test(arguments: bothMethods)
    func findingAColumnThatMayNotEnterIsReadAsOptimality(_ method: Simplex.Method) async throws {
        for e in [5e-12, 2e-12] {
            for presolve in [true, false] {
                let analysis = try await Simplex(method, presolve: presolve, scaling: .none).solve(Self.model(e))
                withKnownIssue("a column whose only pivot is below 1e-11 is set aside, and the primal loop answers optimal") {
                    Self.anOptimalAnswerIsTheOptimum(analysis, e, "\(method), e \(e), presolve \(presolve)")
                }
            }
        }
    }
}
