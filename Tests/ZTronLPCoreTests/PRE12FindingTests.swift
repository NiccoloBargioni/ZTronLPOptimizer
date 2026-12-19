// Open findings of group PRE-12 (implied free columns), kept as bare failing tests: red on
// purpose (2026-12-13). Nothing here is repaired; each is put to the owner.

import Foundation
import Testing
import ZTronLPNumerics
@testable import ZTronLPCore

@Suite struct PRE12FindingTests {
    /// The author's finding of PRE-12.1 (low), measured in exact arithmetic before the
    /// build (`handoff/redgreen-pre12/exact-implied.py`, part 2: 628 of 200,000 random
    /// cases). The row reads the residuals rounded outward "so that a bound it gives never
    /// claims more than the data", and leaves the difference and the quotient as they are,
    /// rounded to nearest: the bound as a double can lie one unit in the last place inside
    /// the exact implied bound and cut off a double that satisfies the row.
    ///
    /// `0.3x + y ≤ 4.1`, y fixed at 1.7, x in [0, 10]. The residual without x is 1.7
    /// exactly, so nothing is rounded outward. With the doubles read as exact numbers
    /// (python3 -I, fractions.Fraction): x = 0x1.fffffffffffffp+2 = 7.999999999999999
    /// satisfies the row, 0.3·x + 1.7 is 4.44e-17 below 4.1. The function gives
    /// fl(fl(4.1 − 1.7) / 0.3) = fl(2.3999999999999995 / 0.3) = 0x1.ffffffffffffep+2, one
    /// double below: the difference rounds down and the quotient rounds down again.
    /// What should hold: the implied upper bound is not below a double that satisfies the
    /// row. The other reading, the owner's to choose: the difference and the quotient
    /// rounded outward as well, as `LinearPropagator.impliedBounds` does. For
    /// `isImpliedFree` the error is below its tolerance only where the bound is small: from
    /// a magnitude of about 1e9 one unit in the last place is above the tolerance, and the
    /// closing review built that case (`ReviewPRE12GroupCoreFindingTests`).
    @Test func theImpliedUpperBoundKeepsEveryDoubleThatSatisfiesTheRow() {
        let inf = Double.infinity
        let a = SparseCSC.fromTriplets(rows: 1, cols: 2, [(row: 0, col: 0, value: 0.3), (row: 0, col: 1, value: 1.0)])
        let lp = CompiledLP(a: a, c: [0, 0], xl: [0, 1.7], xu: [10, 1.7], rl: [-inf], ru: [4.1])
        let workspace = PresolveWorkspace(lp, tolerances: .default, mode: .full)
        let feasible = 0x1.fffffffffffffp+2
        let upper = workspace.impliedBounds(column: 0, row: 0).upper
        #expect(upper != nil && (upper ?? 0) >= feasible, "x ≤ \(String(describing: upper)) cuts off x = \(feasible)")
    }

    /// A note of the group's closing review that came without a test (low, wording). The
    /// header of `PresolveRules+FreeColumnSingletons.swift` says, where it argues that the
    /// implied-free test is not circular: "doubleton equations are mode `.reduceMILP`".
    /// `Presolve.Mode` has the cases `.off`, `.boundsOnly` and `.full` and no other today:
    /// `.reduceMILP` is a mode of the specification (§7.4, §7.8) that is not built, and the
    /// rule runs in `.full` on a problem with integer columns too.
    /// What should hold: every mode the file names is a mode. (The list of modes is written
    /// out here, `Mode` is not `CaseIterable`: a group that adds a mode adds it here.)
    @Test func everyModeTheRuleFileNamesIsAModeOfPresolve() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent()
        let file = root.appendingPathComponent("Sources/ZTronLPCore/Model/PresolveRules+FreeColumnSingletons.swift")
        let text = try String(contentsOf: file, encoding: .utf8)
        let modes = Set([Presolve.Mode.off, .boundsOnly, .full].map { "\($0)" })
        var named: Set<String> = []
        for piece in text.components(separatedBy: "mode `.").dropFirst() {
            named.insert(String(piece.prefix { $0.isLetter || $0.isNumber }))
        }
        #expect(!named.isEmpty, "the file names no mode: the test reads nothing")
        #expect(named.isSubset(of: modes), "named: \(named.sorted()); modes: \(modes.sorted())")
    }
}
