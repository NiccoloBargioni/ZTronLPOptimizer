import Testing
import ZTronLPCore
import ZTronLPTestSupport
@testable import ZTronLPInteriorPoint
@testable import ZTronLPSimplex

// The warning of specification v0.2 §4.3 on the vertex crossover-lite returns (fix cycle of the
// closing review of group STB-04, B1 and B2): "A point that passes the relative rule with an
// absolute row violation above 1e-6 adds one warning naming the row, the violation, and the
// rounding floor of that row." The crossover's record is `Simplex.postsolved`'s, as the
// simplex's own is; it carries the warning under the simplex's conditions, with the interior
// point's tolerances, which are the crossover engine's, and a progress listener hears it once.
//
// The model is the large-term row of `RoundingFloorWarningTests`: x and y fixed at 1, the row
// `balance` 1e12·x − 1e12·y ≥ 1e-3. The activity at (1, 1) is exactly 0, so the point misses
// the row by exactly 1e-3; the relative rule lets it pass (1e-7 · 2e12 = 2e5); the row's rounding
// floor is 4·ulp(2e12) = 2⁻¹⁰. In exact arithmetic the model has no feasible point. With the
// presolve on, presolve fixes both columns and removes the row, and the answer is not a
// crossover's; without it the interior point does not converge on it and the simplex decides
// from its last iterate: "optimal" at (1, 1), the crossover's vertex.

private func largeTermRow() -> CompiledLP {
    CompiledLP(
        a: SparseCSC.fromTriplets(rows: 1, cols: 2, [(row: 0, col: 0, value: 1e12), (row: 0, col: 1, value: -1e12)]),
        c: [1, 1], xl: [1, 1], xu: [1, 1], rl: [1e-3], ru: [.infinity],
        names: LPNames(columns: ["x", "y"], rows: ["balance"]))
}

private func roundingWarnings(_ texts: [String]) -> [String] {
    texts.filter { $0.contains("rounding floor") }
}

@Suite struct CrossoverRoundingFloorWarningTests {
    /// B1. What should hold: the answer is the crossover's vertex, "optimal" at (1, 1) with the
    /// violation (0, 1e-3), and its record carries the one warning of §4.3, naming the row, the
    /// violation and the row's floor.
    @Test func aCrossoverVertexAboveTheThresholdCarriesTheWarning() async throws {
        let analysis = try await InteriorPoint(presolve: false).solve(largeTermRow())
        let crossover = try #require(analysis.crossover, "the answer is not a crossover's: \(analysis.status)")
        #expect(crossover.status == .optimal, "the crossover: \(crossover.status)")
        #expect(analysis.status == .optimal, "\(analysis.status)")
        #expect(analysis.primal == [1, 1])
        #expect(analysis.violation == Violation(bounds: 0, rows: 1e-3))
        let warnings = roundingWarnings(analysis.warnings)
        #expect(warnings.count == 1, "\(analysis.warnings)")
        let text = warnings.first ?? ""
        #expect(text.contains("balance"), "the row's name; \(text)")
        #expect(text.contains("\(1e-3)"), "the violation; \(text)")
        #expect(text.contains("\(0x1p-10)"), "the row's floor; \(text)")
    }

    /// B2, on the interior point's crossover. What should hold: a listener of the solve hears
    /// the warning the record holds, once.
    @Test func aListenerHearsTheCrossoversRoundingFloorWarningOnce() async throws {
        let recorder = EventRecorder()
        let analysis = try await InteriorPoint(presolve: false).solve(largeTermRow(), context: recorder.context)
        let heard = await recorder.finish().compactMap { event -> String? in
            if case .warning(let text) = event { return text }
            return nil
        }
        #expect(analysis.crossover?.status == .optimal, "\(String(describing: analysis.crossover?.status))")
        let held = roundingWarnings(analysis.warnings)
        #expect(held.count == 1, "the record: \(analysis.warnings)")
        #expect(roundingWarnings(heard) == held, "heard: \(heard); the record: \(analysis.warnings)")
    }
}
