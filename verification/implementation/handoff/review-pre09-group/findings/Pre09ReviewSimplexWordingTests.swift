import Foundation
import Testing
import ZTronLPCore
import ZTronLPNumerics
@testable import ZTronLPSimplex

/// Closing review of group PRE-09, finding W4 (low): what the simplex says of presolve's
/// record of an improving column still describes rule 4's empty column only. The comment
/// "An empty column that improves forever makes a feasible model unbounded" and the warning
/// of a withdrawn ray, "the model is unbounded along a column that is in no row, …; the
/// engine's own ray, of the rest of the model, is not returned", are false where the record
/// is P4's: the column is in rows and in the reduced problem the engine solved. The
/// warning is user-visible; the withdrawn path was not reached by this review (read, not
/// run), so the test reads the text. Compiles in `Tests/ZTronLPSimplexTests`.
@Suite struct Pre09ReviewSimplexWordingTests {
    @Test func theWarningOfAWithdrawnRayDoesNotSayTheColumnIsInNoRow() async throws {
        // Green: the record is P4's, and its column is in a row of what the engine solves.
        let lp = denseLP(c: [1, -1], rows: [[1, 1]], rl: [-inf], ru: [10], xl: [-inf, 0], xu: [5, 20])
        let pre = Presolve.run(lp)
        #expect(pre.unboundedColumn == 0 && pre.columnOrigin.contains(0) && pre.reduced.m == 1)
        // Red: the warning says the column is in no row.
        let here = URL(fileURLWithPath: #filePath)
        let file = here.deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Sources/ZTronLPSimplex/Simplex.swift")
        let source = try String(contentsOf: file, encoding: .utf8)
        #expect(!source.contains("the model is unbounded along a column that is in no row"))
    }
}
