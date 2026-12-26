// Which searches for a point behind an unbounded root LP have a limit of their own on nodes (specification v0.2 §9.5;
// §13.17, item 105): those with an integer column that has no end, and no other. The session's, beside the repair
// pass's `PointSearchTests.swift`.

import Testing
import ZTronLPCore
@testable import ZTronLPBranchAndBound

@Suite struct PointSearchLimitTests {
    /// Integer columns that all have an end make a tree that ends, and the first run has no limit of its own there,
    /// however many they are: the caller's limits are what ends it sooner, as before the search had limits. With one
    /// open column it has 20 nodes for each column that can be split. (A limit of 100,000 nodes on every search was
    /// what the pass built; it ends no search that goes on for ever, and would leave open what a search of that
    /// length decided before.)
    @Test func onlyAnOpenColumnGivesTheSearchALimitOfItsOwn() {
        let long = PointSearchTests.long
        #expect(long.splitIntegerColumns.count == 25 && long.openIntegerColumns.isEmpty, "the premise: 25 binary columns")
        #expect(long.firstRunNodesOfAPointSearch == nil)
        #expect(PointSearchModels.parity().firstRunNodesOfAPointSearch == nil)
        #expect(PointSearchModels.withoutAPoint.firstRunNodesOfAPointSearch == 40)
        #expect(PointSearchModels.parity(open: true).firstRunNodesOfAPointSearch == 240)
        #expect(PointSearchModels.parity(byRows: true).firstRunNodesOfAPointSearch == 220)
    }

    /// A column whose bounds are further apart than `pointSearchOpenRange` is open, and the limit is there: a bound of
    /// a million ends no dive that anybody waits for.
    @Test func aBoundOfAMillionIsALimitedSearch() {
        let lp = PointSearchModels.dense(
            c: [0, 0, -1], rows: [[1, 1, 0]], rl: [0], ru: [.infinity], xl: [0, 0, 0], xu: [1_000, 1_000_000, .infinity],
            integer: [0, 1, 2])
        #expect(lp.openIntegerColumns == [1] && lp.firstRunNodesOfAPointSearch == 40, "\(lp.openIntegerColumns)")
    }
}
