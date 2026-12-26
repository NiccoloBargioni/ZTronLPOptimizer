// A finding of the review of group PRE-09 (presolve rule P4, dominated columns) that lies in
// the simplex: kept as a failing test, saying what should hold. The suite fails on purpose.
// Report: verification/implementation/handoff/review-pre09-group/report.md.

import Foundation
import Testing
import ZTronLPCore
import ZTronLPNumerics
@testable import ZTronLPSimplex

@Suite struct ImprovingColumnWordingFindingTests {
    /// Review of PRE-09, finding W4 (low; also the author's finding 4). What the simplex
    /// says of the presolve's record of an improving column still describes rule 4's empty
    /// column only: the comment "An empty column that improves forever makes a feasible
    /// model unbounded" and the warning of a withdrawn ray, "the model is unbounded along a
    /// column that is in no row, …; the engine's own ray, of the rest of the model, is not
    /// returned". Where the record is P4's the column is in rows and in the reduced problem
    /// the engine solved. The warning is user-visible. No run of the author or of the
    /// review reached the withdrawn path (read, not run), so the test reads the text.
    /// `InteriorPoint.swift` has the same wording in a comment.
    @Test func theWarningOfAWithdrawnRayDoesNotSayTheColumnIsInNoRow() async throws {
        // The record is P4's, and its column is in a row of what the engine solves.
        let lp = denseLP(c: [1, -1], rows: [[1, 1]], rl: [-inf], ru: [10], xl: [-inf, 0], xu: [5, 20])
        let pre = Presolve.run(lp)
        #expect(pre.unboundedColumn == 0 && pre.columnOrigin.contains(0) && pre.reduced.m == 1)
        // The warning says the column is in no row.
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent()
        let source = try String(
            contentsOf: root.appendingPathComponent("Sources/ZTronLPSimplex/Simplex.swift"), encoding: .utf8)
        #expect(!source.contains("the model is unbounded along a column that is in no row"))   // today: it does
    }
}
