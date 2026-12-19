import Testing
import ZTronLPCore
import ZTronLPTestSupport

/// Findings of the review of PRE-14.4. Red on the code as it stands.
@Suite struct PRE144FindingTests {
    /// Low. `reduceBasis` is not the inverse of `expandBasis` on a `.fixed` logical of a
    /// merged equation whose ends came one from each row: kept `x + y ≤ 5`, removed
    /// `2x + 2y ≥ 10` (lower end 5 from the removed row), merged [5, 5]. The reduced
    /// `.fixed` expands (no duals) to the kept row at its own upper end, the removed row
    /// basic, and comes back `.atUpper`. This is the one of the 600 planted bases that the
    /// comment of `reduceBasis` says "was not looked into" (seed 93, P7 alone, the basis of
    /// columns: row 4 of [−inf, 12.112…] with row 5, λ = −0.8308, merged [12.112…, 12.112…]).
    /// What should hold: the way back gives the basis it came from.
    @Test func aFixedMergedEquationWithAnEndFromEachRowReducesBackFixed() {
        let inf = Double.infinity
        let lp = denseLP(rows: [[1, 1], [2, 2]], rl: [-inf, 10], ru: [5, inf], c: [1, 2], xl: [0, 0], xu: [10, 10])
        let pre = Presolve.run(lp, options: Presolve.Options(rules: [.duplicateRows]))
        guard pre.rowOrigin == [0], pre.columnOrigin == [0, 1] else {
            Issue.record("rows \(pre.rowOrigin), columns \(pre.columnOrigin)")
            return
        }
        #expect(pre.reduced.rl == [5] && pre.reduced.ru == [5], "[\(pre.reduced.rl), \(pre.reduced.ru)]")
        let reduced = Basis(status: [.basic, .atLower, .fixed], basic: [0])
        for (form, expanded) in [("no duals", pre.expandBasis(reduced)), ("dual 0", pre.expandBasis(reduced, duals: [0]))] {
            #expect(expanded.status == [.basic, .atLower, .atUpper, .basic], "\(form): \(expanded.status)")
            #expect(pre.reduceBasis(expanded) == reduced, "\(form): back \(pre.reduceBasis(expanded).status)")
        }
    }
}
