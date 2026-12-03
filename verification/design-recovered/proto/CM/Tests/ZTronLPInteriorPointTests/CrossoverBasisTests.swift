import Testing
import ZTronLPCore
import ZTronLPInteriorPoint
import ZTronLPSimplex
import ZTronLPTestSupport

/// `InteriorPointAnalysis.finalBasis` is the basis of the vertex the crossover returns. Given
/// to a simplex solve without presolve, it is optimal in 0 iterations (specification v0.2 §6,
/// "Zero-pivot basis"), whichever method checks it.
@Suite struct CrossoverBasisTests {
    /// Solves `lp` with the interior point and warm-starts both simplex methods, without
    /// presolve, from its final basis. `nil` when neither pivots, "no vertex" when the solve
    /// has no optimal crossover (presolve solved the problem, or it has no optimum).
    static func defect(of lp: CompiledLP, presolve: Bool = true) async throws -> String? {
        let analysis = try await InteriorPoint(presolve: presolve).solve(lp)
        guard analysis.status == .optimal, analysis.crossover?.status == .optimal, let basis = analysis.finalBasis
        else { return "no vertex" }
        var context = SolveContext()
        context.warmStart = .basis(basis)
        for method in [Simplex.Method.primal, .dual] {
            let warm = try await Simplex(method, presolve: false).solve(lp, context: context)
            if warm.status != .optimal || warm.iterations != 0 {
                return "\(method) warm start: \(warm.status) after \(warm.iterations) iterations"
            }
        }
        return nil
    }

    /// The defects over the first `count` instances of the family, and how many gave a vertex.
    static func familyDefects(count: Int, presolve: Bool = true) async throws -> (wrong: [String], checked: Int) {
        var wrong: [String] = []
        var checked = 0
        for seed in 0..<count {
            let defect = try await defect(of: InstanceGenerator.presolveRich(seed: UInt64(seed)), presolve: presolve)
            if defect == "no vertex" { continue }
            checked += 1
            if let defect { wrong.append("seed \(seed): \(defect)") }
        }
        return (wrong, checked)
    }

    /// min −x₀ + x₁ + 2x₂  s.t.  −x₀ ≤ 1,  x₀ + x₁ + x₂ ≥ 1,  x₁ − x₂ ≤ 0.5,  x₀ ≤ −1,
    /// x₁, x₂ ≥ 0 (finding B3-05): x₀ rests on its own upper bound with reduced cost −2.5.
    @Test func aColumnPinnedAtItsOwnBoundIsNotBasic() async throws {
        let lp = CompiledLP(
            a: SparseCSC.fromTriplets(
                rows: 3, cols: 3, [(0, 0, -1), (1, 0, 1), (1, 1, 1), (1, 2, 1), (2, 1, 1), (2, 2, -1)]),
            c: [-1, 1, 2], xl: [-.infinity, 0, 0], xu: [-1, .infinity, .infinity],
            rl: [-.infinity, 1, -.infinity], ru: [1, .infinity, 0.5])
        let wrong = try await Self.defect(of: lp)
        #expect(wrong == nil, "\(wrong ?? "")")
    }

    @Test func everyCrossoverBasisOfTheFamilyIsOptimal() async throws {
        let (wrong, checked) = try await Self.familyDefects(count: 300)
        #expect(checked > 100, "only \(checked) of 300 instances end in a crossover")
        #expect(wrong.isEmpty, "\(wrong.count) of \(checked): \(wrong.prefix(5))")
    }

    /// Controls: no presolve, so no postsolve; and netlib instances that lose rows to presolve.
    @Test func aCrossoverBasisWithoutPresolveIsOptimal() async throws {
        let (wrong, checked) = try await Self.familyDefects(count: 100, presolve: false)
        #expect(checked > 60 && wrong.isEmpty, "\(wrong.count) of \(checked): \(wrong.prefix(5))")
    }

    @Test(arguments: ["afiro", "adlittle", "stocfor1"])
    func netlibCrossoverBasesWarmStartWithoutAPivot(_ name: String) async throws {
        let wrong = try await Self.defect(of: try NetlibFixtures.load(name))
        #expect(wrong == nil, "\(wrong ?? "")")
    }
}
