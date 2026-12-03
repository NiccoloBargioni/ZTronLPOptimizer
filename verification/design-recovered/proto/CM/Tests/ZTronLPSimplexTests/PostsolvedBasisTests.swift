import Testing
import ZTronLPCore
import ZTronLPNumerics
@testable import ZTronLPSimplex
import ZTronLPTestSupport

/// Specification v0.2 §6, "Zero-pivot basis": the basis that comes with an optimal answer,
/// given to a solve without presolve, is optimal in 0 iterations. A second oracle that uses no
/// engine: the duals of that basis, from a dense solve of Bᵀy = c_B, are the reported duals.
@Suite struct PostsolvedBasisTests {
    /// Solves `lp`, hands the basis that came back to `Simplex(method, presolve: false)` and
    /// says what is wrong with it; `nil` when nothing is, or when `lp` has no optimum.
    static func defect(of lp: CompiledLP, _ method: Simplex.Method, presolve: Bool = true) async throws -> String? {
        let first = try await Simplex(method, presolve: presolve).solve(lp)
        guard first.status == .optimal, let reported = first.dual else { return nil }
        var context = SolveContext()
        context.warmStart = .basis(first.basis)
        let warm = try await Simplex(method, presolve: false).solve(lp, context: context)
        if warm.status != .optimal || warm.iterations != 0 {
            return "the warm start ends \(warm.status) after \(warm.iterations) iterations"
        }
        guard let own = BasisOracle.duals(of: first.basis, in: lp) else { return "not a basis of m independent columns" }
        let flip: Double = lp.sense == .maximize ? -1 : 1
        for i in 0..<lp.m where abs(own[i] - flip * reported[i]) > 1e-7 {
            return "row \(i): the basis has dual \(own[i]), the answer reports \(flip * reported[i])"
        }
        return nil
    }

    /// min x  s.t.  −4x ≥ 4,  −1 ≤ x ≤ 1 (finding A1-02). The row says x ≤ −1 and meets the
    /// column's own lower bound; d = 1 > 0, so x rests on its own bound and the row's dual is 0.
    static let pinnedAtItsOwnBound = denseLP(c: [1], rows: [[-4]], rl: [4], ru: [inf], xl: [-1], xu: [1])

    /// min −x₀ + x₁ + 2x₂  s.t.  −x₀ ≤ 1,  x₀ + x₁ + x₂ ≥ 1,  x₁ − x₂ ≤ 0.5,  x₀ ≤ −1,
    /// x₁, x₂ ≥ 0 (finding B3-05). Optimum (−1, 1.25, 0.75) with duals (0, 1.5, −0.5): x₀ has
    /// reduced cost −2.5 and rests on its own upper bound, not on the bound of the first row.
    static let pinnedWithRowsLeft = denseLP(
        c: [-1, 1, 2], rows: [[-1, 0, 0], [1, 1, 1], [0, 1, -1]], rl: [-inf, 1, -inf], ru: [1, inf, 0.5],
        xl: [-inf, 0, 0], xu: [-1, inf, inf])

    @Test(arguments: bothMethods)
    func aColumnPinnedAtItsOwnBoundByARowThatLeavesNothingToSolve(_ method: Simplex.Method) async throws {
        let wrong = try await Self.defect(of: Self.pinnedAtItsOwnBound, method)
        #expect(wrong == nil, "\(wrong ?? "")")
    }

    @Test(arguments: bothMethods)
    func aColumnPinnedAtItsOwnBoundWithRowsLeft(_ method: Simplex.Method) async throws {
        let wrong = try await Self.defect(of: Self.pinnedWithRowsLeft, method)
        #expect(wrong == nil, "\(wrong ?? "")")
    }

    @Test(arguments: bothMethods)
    func everyPostsolvedBasisOfTheFamilyIsOptimal(_ method: Simplex.Method) async throws {
        var wrong: [String] = []
        var checked = 0
        for seed in 0..<300 {
            let lp = InstanceGenerator.presolveRich(seed: UInt64(seed))
            if try await Simplex(method).solve(lp).status == .optimal { checked += 1 }
            if let defect = try await Self.defect(of: lp, method) { wrong.append("seed \(seed): \(defect)") }
        }
        #expect(checked > 200, "only \(checked) of 300 instances have an optimum")
        #expect(wrong.isEmpty, "\(wrong.count) of \(checked): \(wrong.prefix(5))")
    }

    /// Controls: bases that never went through the postsolve, and netlib instances on which
    /// presolve removes rows and columns without pinning a column at its own bound.
    @Test(arguments: bothMethods)
    func aBasisFromASolveWithoutPresolveIsOptimal(_ method: Simplex.Method) async throws {
        for seed in 0..<100 {
            let wrong = try await Self.defect(of: InstanceGenerator.presolveRich(seed: UInt64(seed)), method, presolve: false)
            #expect(wrong == nil, "seed \(seed): \(wrong ?? "")")
        }
    }

    @Test(arguments: ["afiro", "adlittle", "stocfor1", "scagr7", "beaconfd"])
    func netlibBasesWarmStartWithoutAPivot(_ name: String) async throws {
        let lp = try NetlibFixtures.load(name)
        #expect(Presolve.run(lp).removedRows > 0)
        for method in bothMethods {
            let first = try await Simplex(method).solve(lp)
            var context = SolveContext()
            context.warmStart = .basis(first.basis)
            let warm = try await Simplex(method, presolve: false).solve(lp, context: context)
            #expect(first.status == .optimal && warm.status == .optimal && warm.iterations == 0, "\(method): \(warm.iterations)")
        }
    }
}
