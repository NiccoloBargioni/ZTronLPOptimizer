// Findings on the clique table (specification v0.2 §7.9, group PRB-02), kept red: each test
// says what should hold and fails while it does not. Nothing is repaired here.

import Testing
@testable import ZTronLPCore

@Suite struct CliqueTableFindingTests {
    /// A table whose cliques all share their lowest literal should cost about what a table
    /// of as many cliques costs that share none. It does not: `add` looks for a clique that
    /// is already stored among all cliques of the new clique's lowest literal, and
    /// `mergeEdges()` rebuilds the table through `add` twice and starts each containment
    /// test from the id list of the clique's lowest literal, so both are quadratic in the
    /// number of cliques of one literal. The rows `x_i − y ≤ 0` with y in column 0 give such
    /// a table: every clique {ȳ, x_i} has ȳ lowest.
    ///
    /// Measured by the author in a debug build (2026-12-22): 5,000, 10,000 and 20,000 such
    /// cliques take `add` 1.4 s, 5.5 s and 22 s and `mergeEdges()` 3.2 s, 12.6 s and 74 s,
    /// where 20,000 cliques without a shared literal take 0.07 s and 0.12 s. The test asks
    /// for at most 20 times the cost of the cliques that share nothing, on 4,000 cliques
    /// (about 100 times today). Not a wrong answer: time.
    @Test func manyCliquesWithOneLowestLiteralCostAboutWhatAsManyApartCost() {
        let count: Int32 = 4_000
        let hub = Literal(column: 0, complemented: true)
        let clock = ContinuousClock()
        func seconds(_ duration: Duration) -> Double {
            Double(duration.components.seconds) + Double(duration.components.attoseconds) * 1e-18
        }

        var shared = CliqueTable()
        let addingShared = seconds(
            clock.measure {
                for k in 1...count { shared.add([Literal(column: k, complemented: false), hub], origin: .row) }
            })
        let mergingShared = seconds(clock.measure { shared.mergeEdges() })
        #expect(shared.cliques.count == Int(count))

        // The fastest of three runs of the table that shares no literal.
        var addingApart = Double.infinity
        var mergingApart = Double.infinity
        for _ in 0..<3 {
            var apart = CliqueTable()
            let adding = seconds(
                clock.measure {
                    for k in 0..<count {
                        apart.add(
                            [Literal(column: 2 * k, complemented: false), Literal(column: 2 * k + 1, complemented: false)],
                            origin: .row)
                    }
                })
            let merging = seconds(clock.measure { apart.mergeEdges() })
            #expect(apart.cliques.count == Int(count))
            addingApart = min(addingApart, adding)
            mergingApart = min(mergingApart, merging)
        }
        #expect(addingShared < 20 * addingApart, "add: \(addingShared) s against \(addingApart) s")
        #expect(mergingShared < 20 * mergingApart, "mergeEdges: \(mergingShared) s against \(mergingApart) s")
    }
}
