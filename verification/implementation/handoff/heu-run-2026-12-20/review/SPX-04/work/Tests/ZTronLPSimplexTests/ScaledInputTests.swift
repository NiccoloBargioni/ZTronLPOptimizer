import Testing
import ZTronLPCore
import ZTronLPSimplex

// `Simplex.solve` on a problem that arrives scaled (`CompiledLP.scaling != nil`): found by the
// review of STB-01.3, and older than that step. Only with the presolve off: a presolve that
// runs hands on a problem without factors, whatever it removes
// (`UnboundedClaimTests.aPresolveThatRunsHandsOnAProblemWithoutFactors`).
//
// A finding is a test that fails on the code as it stands: its assertion is in a function of
// its own, which a repair leaves as it is, and the test runs it under `withKnownIssue`, which
// fails in turn once it passes. The run without it is in
// `verification/implementation/handoff/redgreen-stb01/`.

@Suite struct ScaledInputTests {
    /// max 3x + 5000y with x ≤ 4, 2000y ≤ 12, 3x + 2000y ≤ 18: the optimum is 36 at (2, 0.006).
    static func plain() -> CompiledLP {
        denseLP(
            c: [3, 5000], rows: [[1, 0], [0, 2000], [3, 2000]], rl: [-inf, -inf, -inf], ru: [4, 12, 18],
            sense: .maximize)
    }

    static func theObjectiveIsTheOptimum(_ value: Double?, _ label: String) {
        #expect(abs((value ?? .nan) - 36) < 1e-9, "\(label): objective \(String(describing: value))")
    }

    /// The control: the problem as compiled, and its scaled copy with the presolve on. The
    /// copy is a problem in its own right, with the same optimum at the scaled point.
    @Test(arguments: bothMethods)
    func aScaledCopyHasTheSameOptimum(_ method: Simplex.Method) async throws {
        let plain = Self.plain()
        let reference = try await Simplex(method).solve(plain)
        #expect(reference.status == .optimal)
        Self.theObjectiveIsTheOptimum(reference.objectiveValue, "as compiled")

        let arrived = Scaler.scale(plain, mode: .geometricEquilibration)
        let factors = try #require(arrived.scaling)
        #expect(!factors.columns.contains(1))
        let analysis = try await Simplex(method).solve(arrived)
        #expect(analysis.status == .optimal)
        Self.theObjectiveIsTheOptimum(analysis.objectiveValue, "scaled, presolve on")
        let point = try #require(analysis.primal)
        #expect(abs(arrived.objective(at: point) - 36) < 1e-9, "point \(point)")
    }

    /// The finding: with the presolve off the engine's copy composes the factors, the point
    /// comes back in the space before the first scaling, and the objective is read on the
    /// problem that arrived: 192.9375 where the optimum is 36.
    @Test(arguments: bothMethods)
    func findingAScaledInputWithoutPresolveReportsAnotherObjective(_ method: Simplex.Method) async throws {
        let arrived = Scaler.scale(Self.plain(), mode: .geometricEquilibration)
        let analysis = try await Simplex(method, presolve: false).solve(arrived)
        #expect(analysis.status == .optimal)
        withKnownIssue("Simplex.solve on a scaled input, presolve off: the point and the objective are of two spaces") {
            Self.theObjectiveIsTheOptimum(analysis.objectiveValue, "scaled, presolve off")
        }
    }

    /// min −x with y = 1024·x and x, y ≥ 0: unbounded along (1, 1024).
    static func tied() -> CompiledLP {
        denseLP(c: [-1, 0], rows: [[-1024, 1]], rl: [0], ru: [0])
    }

    static func theRayIsOneOfTheProblemThatArrived(_ ray: [Double]?, _ arrived: CompiledLP, _ label: String) {
        guard let ray else {
            Issue.record("\(label): no ray")
            return
        }
        #expect(arrived.rayCheck(ray) == nil, "\(label): ray \(ray), excess \(String(describing: arrived.rayCheck(ray)))")
    }

    /// The same two spaces for an "unbounded" answer (closing review of STB-01, finding 2).
    /// With the presolve on, the problem that arrived is the problem: the ray passes
    /// `rayCheck` on it. With the presolve off the ray comes back in the space before the
    /// first scaling: it is a ray of the problem before scaling and none of the one the
    /// caller handed in.
    @Test(arguments: bothMethods)
    func findingAScaledInputWithoutPresolveReturnsARayOfAnotherSpace(_ method: Simplex.Method) async throws {
        let plain = Self.tied()
        let arrived = Scaler.scale(plain, mode: .geometricEquilibration)
        let factors = try #require(arrived.scaling)
        #expect(!factors.columns.contains(1))

        let with = try await Simplex(method).solve(arrived)
        #expect(with.status == .unbounded, "\(with.status)")
        Self.theRayIsOneOfTheProblemThatArrived(with.primalRay, arrived, "presolve on")

        let without = try await Simplex(method, presolve: false).solve(arrived)
        #expect(without.status == .unbounded, "\(without.status)")
        #expect(plain.rayCheck(without.primalRay ?? []) == nil, "\(String(describing: without.primalRay))")
        withKnownIssue("Simplex.solve on a scaled input, presolve off: the ray is of the space before the first scaling") {
            Self.theRayIsOneOfTheProblemThatArrived(without.primalRay, arrived, "presolve off")
        }
    }
}
