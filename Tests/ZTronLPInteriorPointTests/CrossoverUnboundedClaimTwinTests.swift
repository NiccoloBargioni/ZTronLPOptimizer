import Testing
import ZTronLPCore
import ZTronLPTestSupport
@testable import ZTronLPInteriorPoint
@testable import ZTronLPSimplex

// Twin of `CrossoverUnboundedClaimTests.onTheReviewsModelTheInteriorPointAnswersUnbounded` (written
// by the session on 2026-12-24; specification v0.2 §13.17 item 88 (b)). That test is left as it
// was written. It is red since row PRE-10.6 (2026-12-12; the row's text names it, and
// `handoff/pre10-author/repair/author-report.md`, point 7): with the slack rule among the default
// rules presolve settles its models alone, v and y being slacks, w fixed and x the column that
// improves forever, and the interior point answers `.unbounded` on that path with a point and no
// crossover, so the line that asks `analysis.crossover?.primalRay` has nothing to read. The
// answer is right, and since the repair of 2026-12-23 it rests on a ray that passed the check on
// the problem as given (`Simplex.provenPresolveRay`), kept in `InteriorPointAnalysis.presolveRay`.
// Here: the same twelve models with presolve on and off, the status, and the ray the answer
// rests on wherever it is kept, which is how the search reads it
// (`BranchAndBound.swift`: `crossover?.primalRay ?? presolveRay`).
//
// What stays open, and is the old test's red line: `presolveRay` has the access level `package`,
// so a caller of `InteriorPoint` cannot read the ray of such an answer, where `Simplex` hands the
// same ray on in `primalRay`. A public place for it is a public declaration: the owner's.

@Suite struct CrossoverUnboundedClaimTwinTests {
    @Test func onTheReviewsModelTheAnswerIsUnboundedAndRestsOnARayThatPasses() async throws {
        let inf = Double.infinity
        var byPresolve = 0, byCrossover = 0
        for big in [1e8, 1e6, 1e4, 1.0] {
            for small in [1e-3, 1e-2, 1.0] {
                // Columns w, v, x, y.
                let lp = CrossoverUnboundedClaimTests.dense(
                    c: [big, 0, -small, 0], rows: [[0, 0, 1, -1], [1, 1, 0, 0]], rl: [0, 1.5], ru: [0, 1.5]
                ).withColumnBounds(xl: [1, 0, 0, 0], xu: [2, 1, inf, inf])
                for presolve in [true, false] {
                    let label = "costs \(big) and \(-small), presolve \(presolve)"
                    let analysis = try await InteriorPoint(presolve: presolve).solve(lp)
                    #expect(analysis.status == .unbounded, "\(label): \(analysis.status)")
                    if analysis.crossover?.primalRay != nil { byCrossover += 1 } else if analysis.presolveRay != nil { byPresolve += 1 }
                    let ray = try #require(analysis.crossover?.primalRay ?? analysis.presolveRay, "\(label)")
                    #expect(lp.rayCheck(ray) == nil, "\(label): ray \(ray)")
                }
            }
        }
        // Both places are read: without presolve the ray is the crossover's, with it presolve's.
        #expect(byCrossover >= 1 && byPresolve >= 1, "\(byCrossover) rays of the crossover, \(byPresolve) of presolve")
    }
}
