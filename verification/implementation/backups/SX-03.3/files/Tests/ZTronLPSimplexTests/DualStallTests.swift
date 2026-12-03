import Testing
import ZTronLPCore
import ZTronLPNumerics
@testable import ZTronLPSimplex

// Finding B2-03: on the planted LP of seed 1356 (36 × 78) the dual method reaches the optimal
// objective and then makes dual-degenerate pivots until the iteration cap. `.onStall` has to
// answer that with its cost perturbation.

@Suite struct DualStallTests {
    /// Two of the configurations the finding lists. The iteration limit keeps the run short
    /// while the stall exists; the finder saw the objective stand still from pivot 2,000 on.
    static func configurations(_ perturbation: Simplex.Perturbation) -> [(String, Simplex)] {
        [
            (
                "dense LU, equilibration",
                Simplex(
                    .dual, factorization: .denseLU, perturbation: perturbation, maxIterations: 8_000,
                    presolve: false, scaling: .equilibration)
            ),
            (
                "sparse QR, unscaled",
                Simplex(
                    .dual, factorization: .sparseQR, perturbation: perturbation, maxIterations: 8_000,
                    presolve: false, scaling: .none)
            ),
        ]
    }

    static func expectPlantedOptimum(_ analysis: SimplexAnalysis, _ planted: ProbePlanted, _ label: String) {
        #expect(analysis.status == .optimal, "\(label): \(analysis.status) after \(analysis.iterations) pivots")
        if let objective = analysis.objectiveValue {
            #expect(abs(objective - planted.opt) <= 1e-6 * (1 + abs(planted.opt)), "\(label): objective \(objective)")
        }
    }

    @Test func aDualDegenerateStallIsPerturbed() async throws {
        let planted = probeInstance(1356, 60, 80, hard: false)
        var results: [(String, SimplexAnalysis)] = []
        for (label, strategy) in Self.configurations(.onStall) {
            let analysis = try await strategy.solve(planted.lp)
            results.append((label, analysis))
        }
        withKnownIssue("B2-03: the dual method stalls to the iteration limit; .onStall never fires") {
            for (label, analysis) in results { Self.expectPlantedOptimum(analysis, planted, label) }
        }
    }

    /// Control: perturbing from the first iteration solves the same LP, before and after.
    @Test func perturbingFromTheStartSolvesTheSameProblem() async throws {
        let planted = probeInstance(1356, 60, 80, hard: false)
        for (label, strategy) in Self.configurations(.always) {
            let analysis = try await strategy.solve(planted.lp)
            Self.expectPlantedOptimum(analysis, planted, "always, \(label)")
        }
    }

    /// Control: a run that never reaches a stall check is the same run with and without `.onStall`.
    @Test func aShortRunIsNotPerturbed() async throws {
        let lp = denseLP(
            c: [3, 5], rows: [[1, 0], [0, 2], [3, 2]], rl: [-inf, -inf, -inf], ru: [4, 12, 18], sense: .maximize)
        let off = try await Simplex(.dual, perturbation: .off, presolve: false).solve(lp)
        let onStall = try await Simplex(.dual, perturbation: .onStall, presolve: false).solve(lp)
        #expect(off.status == .optimal && onStall.status == .optimal)
        #expect(onStall.iterations == off.iterations && onStall.iterations < 100)
        #expect(onStall.basis == off.basis)
        #expect(abs(try #require(onStall.objectiveValue) - 36) <= 1e-9)
    }
}
