import Testing
import ZTronLPCore
import ZTronLPInteriorPoint
import ZTronLPSimplex
import ZTronLPBranchAndBound

private let inf = Double.infinity

/// What `SolveStatus.infeasibleOrUnbounded` documents for branch and bound: a model with
/// integer columns whose LP relaxation is unbounded is answered `.infeasibleOrUnbounded`,
/// whether the integer model is in fact unbounded or infeasible. The search does not decide.
@Suite struct UnboundedRelaxationTests {
    /// min −x − y  s.t.  x − y ≤ 1, x, y ≥ 0 integer: unbounded along x = y = k.
    static let integerUnbounded = denseMIP(c: [-1, -1], rows: [[1, -1]], rl: [-inf], ru: [1], integer: [0, 1])
    /// max y  s.t.  y − 2x ≥ 0, x ∈ {0, …, 3}, y ≥ 0 continuous: unbounded in the continuous column.
    static let continuousUnbounded = denseMIP(
        c: [0, 1], rows: [[-2, 1]], rl: [0], ru: [inf], xu: [3, inf], integer: [0], sense: .maximize)
    /// min −x  s.t.  2x − 2y = 1, x, y ≥ 0 integer: the relaxation is unbounded, but no integer
    /// point satisfies the row (its left side is even), so the model is infeasible.
    static let integerInfeasible = denseMIP(c: [-1, 0], rows: [[2, -2]], rl: [1], ru: [1], integer: [0, 1])

    static let models: [(name: String, lp: CompiledLP)] = [
        ("integer model, unbounded", integerUnbounded), ("unbounded continuous column", continuousUnbounded),
        ("integer model, infeasible", integerInfeasible),
    ]

    func expectUndecided<A: SolutionAnalysis>(_ analysis: A, _ label: String) {
        #expect(analysis.status == .infeasibleOrUnbounded, "\(label): \(analysis.status)")
        #expect(!analysis.status.hasSolution && analysis.objectiveValue == nil && analysis.primal == nil, "\(label)")
        #expect(analysis.bound == nil, "\(label)")
        #expect(analysis.warnings.contains { $0.contains("relaxation is unbounded") }, "\(label): \(analysis.warnings)")
    }

    @Test func anUnboundedRelaxationIsAnsweredInfeasibleOrUnbounded() async throws {
        for (name, lp) in Self.models {
            // The premise: the relaxation is unbounded, with a ray to show for it.
            let relaxation = try await Simplex(.dual).solve(lp.relaxed())
            #expect(relaxation.status == .unbounded && relaxation.primalRay != nil, "\(name): \(relaxation.status)")

            expectUndecided(try await BranchAndBound().solve(lp), "\(name), primal")
            expectUndecided(try await BranchAndBound(engine: Simplex(.dual), deterministic: true).solve(lp), "\(name), dual")
            expectUndecided(try await BranchAndBound(engine: InteriorPoint()).solve(lp), "\(name), interior point")
            expectUndecided(
                try await BranchAndBound(branching: .mostFractional, heuristics: .none).solve(lp), "\(name), plain")
        }
    }

    /// Controls: without integer columns the same relaxation is an LP, and it is `.unbounded`;
    /// with a bound on the ray the integer model has an optimum.
    @Test func withoutIntegerColumnsOrWithABoundTheAnswerIsDecided() async throws {
        let lp = denseMIP(c: [-1, -1], rows: [[1, -1]], rl: [-inf], ru: [1], integer: [])
        let relaxed = try await BranchAndBound().solve(lp)
        #expect(relaxed.status == .unbounded && relaxed.root.primalRay != nil)

        // min −x − y  s.t.  x − y ≤ 1, x ≤ 4, y ≤ 5: optimum −9 at (4, 5).
        let boxed = denseMIP(c: [-1, -1], rows: [[1, -1]], rl: [-inf], ru: [1], xu: [4, 5], integer: [0, 1])
        #expect(bruteForce(boxed) == -9)
        let solved = try await BranchAndBound().solve(boxed)
        #expect(solved.status == .optimal && solved.objectiveValue == -9)
    }
}
