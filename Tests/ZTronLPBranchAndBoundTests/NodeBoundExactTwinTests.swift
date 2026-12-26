// Twins of two tests of `NodeBoundExactTests`, written by the session on 2026-12-24
// (specification v0.2 §13.17, item 94 (e)).
//
// `noBoundOfAnOptimalNodeIsAboveTheNodesExactOptimum` and
// `noBoundOfTheReviewsSearchesIsAboveWhatItsMultipliersProve` were green where they were written
// and are red since rule M1 keeps an end from the engine that it knows too coarsely (item 92):
// 4,406 of 54,998 bounds "above what the multipliers prove", by up to 5e-8 of their size. Their
// judge reads a bound that a column does not have from the objective alone. The search reads it
// from the rows of the whole problem first (`CompiledLP.dualBound(y:near:missing:)`, step 2:
// `impliedColumnBounds`, which the propagator rounds outward), and until that day rule M1 had
// written those ends into the problem, where the judge found them. On the ill-conditioned models
// with rows of 1e8 the presolved problem now has 4 to 7 columns without a bound of their own.
// The bounds are the same proof as before; the judge did not follow it.
//
// The two tests are left as they are. Here the judge reads a missing bound as the search does:
// the one the rows imply, and only then the one the objective gives.

import Foundation
import Testing
import ZTronLPCore
@testable import ZTronLPSimplex
import ZTronLPTestSupport
@testable import ZTronLPBranchAndBound

@Suite struct NodeBoundExactTwinTests {
    typealias S = ReviewDEF01GroupSearches

    /// As `NodeBoundProof.excess(of:on:y:)`, over a box in which a bound the problem does not have
    /// is the one its rows imply, and the one made from the objective where they imply none.
    /// `onTheObjective` counts the reduced costs that lean on a bound of the last kind: there the
    /// search reads its reach (step 3 of `dualBound(y:near:missing:)`), which proves nothing
    /// (`NodeBoundReachFindingTests`), and the two need not agree.
    static func excess(of bound: Double, on lp: CompiledLP, y given: [Double]) -> (excess: Double?, onTheRows: Int, onTheObjective: Int) {
        guard bound.isFinite, given.count == lp.m, given.allSatisfy(\.isFinite) else { return (nil, 0, 0) }
        var y = given
        for i in 0..<lp.m where (y[i] > 0 && !lp.rl[i].isFinite) || (y[i] < 0 && !lp.ru[i].isFinite) { y[i] = 0 }
        let made = NodeBoundProof.box(of: lp, below: bound)
        let implied = lp.impliedColumnBounds
        var left = NodeBoundExactSum()
        left.add(bound)
        left.add(-lp.c0)
        for i in 0..<lp.m where y[i] != 0 { left.add(-y[i], y[i] > 0 ? lp.rl[i] : lp.ru[i]) }
        var (onTheRows, onTheObjective) = (0, 0)
        for j in 0..<lp.n {
            let entries = lp.a.colStart[j]..<lp.a.colStart[j + 1]
            var reducedCost = NodeBoundExactSum()
            reducedCost.add(lp.c[j])
            for p in entries { reducedCost.add(-lp.a.values[p], y[Int(lp.a.rowIndex[p])]) }
            let sign = reducedCost.sign
            if sign == 0 { continue }
            var side = sign > 0 ? lp.xl[j] : lp.xu[j]
            if !side.isFinite {
                let fromRows = implied.map { sign > 0 ? $0.lower[j] : $0.upper[j] } ?? (sign > 0 ? -.infinity : .infinity)
                if fromRows.isFinite {
                    (side, onTheRows) = (fromRows, onTheRows + 1)
                } else {
                    (side, onTheObjective) = (sign > 0 ? made.lower[j] : made.upper[j], onTheObjective + 1)
                }
            }
            guard side.isFinite else { return (nil, onTheRows, onTheObjective) }
            left.add(-lp.c[j], side)
            for p in entries { left.add(lp.a.values[p], y[Int(lp.a.rowIndex[p])], side) }
        }
        return (left.rounded, onTheRows, onTheObjective)
    }

    struct Tally {
        var judged = 0
        /// Bounds whose proof reads a bound that the rows imply.
        var onTheRows = 0
        /// Bounds whose proof reads a bound that neither the problem nor its rows give.
        var onTheObjective = 0
        var above: [String] = []
        var aboveOnTheObjective: [String] = []
        var unjudged = 0
        var largest = -Double.infinity

        mutating func take(_ record: NodeBoundRecord, tag: String) {
            for judged in record.kept {
                let again = NodeBoundExactTwinTests.excess(of: judged.bound, on: judged.lp, y: judged.y)
                guard let excess = again.excess else { unjudged += 1; continue }
                self.judged += 1
                if again.onTheRows > 0 { onTheRows += 1 }
                if again.onTheObjective > 0 { onTheObjective += 1 }
                let size = Swift.max(1, abs(judged.bound))
                largest = Swift.max(largest, excess / size)
                guard excess > size.ulp else { continue }
                let line = "\(tag): \(judged.end): bound \(judged.bound), above by \(excess)"
                if again.onTheObjective > 0 { aboveOnTheObjective.append(line) } else { above.append(line) }
            }
        }
    }

    /// The twin of `noBoundOfAnOptimalNodeIsAboveTheNodesExactOptimum`: the search of the finding
    /// and the one of the second node it names.
    @Test(arguments: [("parallel", Simplex.Method.primal), ("both8Parallel", .dual)])
    func noBoundOfAnOptimalNodeIsAboveWhatItsRowsAndMultipliersProve(kind: String, method: Simplex.Method) async throws {
        let search = S.Search(kind: kind, seed: 35, hard: true, method: method, cuts: false, threads: 1)
        let record = NodeBoundRecord(keeps: true)
        let analysis = try await NodeBoundExactTests.run(search, record)
        var tally = Tally()
        tally.take(record, tag: search.tag)
        print("NodeBoundTwin: \(search.tag): \(analysis.status), judged \(tally.judged), on a bound the rows imply \(tally.onTheRows), on one from the objective \(tally.onTheObjective), above \(tally.above.count) and \(tally.aboveOnTheObjective.count), largest excess \(tally.largest) relative")
        #expect(tally.above.isEmpty, "\(tally.above.prefix(6))")
        #expect(tally.aboveOnTheObjective.isEmpty, "\(tally.aboveOnTheObjective.prefix(6))")
        #expect(tally.unjudged == 0)
        #expect(record.counts["node optimal", default: 0] >= 10, "\(record.counts)")
    }

    /// The twin of `noBoundOfTheReviewsSearchesIsAboveWhatItsMultipliersProve`: all 640 searches of
    /// the review, every bound. Where a proof reads a bound that neither the problem nor its rows
    /// give, the search reads its reach and this judge the objective: such a bound is counted
    /// apart, and is no claim of this test.
    @Test(arguments: 0..<8) func noBoundOfTheReviewsSearchesIsAboveWhatItsRowsAndMultipliersProve(chunk: Int) async throws {
        var searches = 0
        var tally = Tally()
        var counts: [String: Int] = [:]
        let all = S.all
        for index in stride(from: chunk, to: all.count, by: 8) {
            let record = NodeBoundRecord(keeps: true)
            _ = try await NodeBoundExactTests.run(all[index], record)
            searches += 1
            counts.merge(record.counts, uniquingKeysWith: +)
            tally.take(record, tag: all[index].tag)
        }
        print("NodeBoundTwin: chunk \(chunk): \(searches) searches, \(tally.judged) bounds judged, on a bound the rows imply \(tally.onTheRows), on one from the objective \(tally.onTheObjective), above \(tally.above.count), above on one from the objective \(tally.aboveOnTheObjective.count), unjudged \(tally.unjudged), largest excess \(tally.largest) relative")
        for line in tally.above.prefix(20) { print("NodeBoundTwin: chunk \(chunk) ABOVE: \(line)") }
        for line in tally.aboveOnTheObjective.prefix(20) { print("NodeBoundTwin: chunk \(chunk) ABOVE ON THE OBJECTIVE: \(line)") }
        #expect(tally.above.isEmpty, "\(tally.above.count): \(tally.above.prefix(6))")
        #expect(tally.unjudged == 0)
        #expect(searches == 80)
        #expect(counts["node optimal", default: 0] >= 500 && counts["node cutoff", default: 0] >= 50, "\(counts)")
        // Measured on 2026-12-24, all eight chunks: 54,998 bounds judged, none above; 11,676 read a
        // bound that the rows imply, 6,874 one that neither the problem nor its rows give.
        #expect(tally.onTheRows >= 300, "\(tally.onTheRows)")
    }
}

/// What the session found beside the twins, as a failing test: it stays red until it is repaired
/// (specification v0.2 §13.17, item 94 (e)).
@Suite struct NodeBoundExactTwinFindingTests {
    typealias S = ReviewDEF01GroupSearches

    /// Medium (the session's grade). Since rule M1 keeps an end from the engine that it knows too
    /// coarsely (item 92), the presolved problem of an ill-conditioned model has columns without a
    /// bound of their own, and where the propagator of `impliedColumnBounds` finds none for them
    /// either, the bound of a node is read over the reach (`BranchAndBoundConstants.boundBox`
    /// times the point; step 3 of `dualBound(y:near:missing:)`), which proves nothing of the
    /// points beyond it (`NodeBoundReachFindingTests`, item 45). Before that day rule M1 wrote
    /// those ends into the problem, as it computed them. Over the review's 640 searches 6,874 of
    /// 54,998 bounds read such a bound, and 52 of them, all of nodes that ended at the cutoff, are
    /// above what the rows, the objective and the multipliers prove, by up to 1.2e-9 of their size
    /// (0.0019 on 1,603,501.8, `hard_both8Parallel_32 dual cuts t1`). The run knows the ends that
    /// it keeps from the engine, moved out so that they cut nothing off: a proof may read them,
    /// and no engine stops on what a proof reads. Nothing does that yet.
    @Test(arguments: 0..<8) func noBoundOfTheReviewsSearchesIsAboveWhereItReadsABoundThatNothingGives(chunk: Int) async throws {
        var tally = NodeBoundExactTwinTests.Tally()
        let all = S.all
        for index in stride(from: chunk, to: all.count, by: 8) {
            let record = NodeBoundRecord(keeps: true)
            _ = try await NodeBoundExactTests.run(all[index], record)
            tally.take(record, tag: all[index].tag)
        }
        #expect(tally.aboveOnTheObjective.isEmpty, "\(tally.aboveOnTheObjective.count): \(tally.aboveOnTheObjective.prefix(4))")
    }
}
