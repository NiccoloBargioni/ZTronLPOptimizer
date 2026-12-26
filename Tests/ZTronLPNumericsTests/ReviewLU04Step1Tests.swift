// Review of step LU-04.1 (the scatter arrays of the elimination step: `scatter`,
// `scatterMark`, `scatterLoaded`, `loadPivotRow`, `clearPivotRow`), this step alone.
// `ReviewLU04Step1FindingTests`: one test per finding, red while the finding stands.
// `ReviewLU04Step1ConfirmationTests`: what the review checked and found sound that
// `SparseLUTests` does not pin, and the tests that kill the mutants the group's suite let pass.

import Foundation
import Testing
import ZTronLPCore
@testable import ZTronLPNumerics
import ZTronLPTestSupport

private typealias S1Workspace = SparseLU.Workspace

// MARK: - Helpers of this file

/// A workspace written from its rows, each a list of (position, value) kept as it stands (a
/// stored zero, a NaN or a doubled position is an entry). `positionRows` names a row once.
private func s1Built(m: Int, _ rows: [[(Int, Double)]]) -> S1Workspace {
    var w = S1Workspace(m: m)
    for (i, row) in rows.enumerated() {
        for (p, value) in row {
            w.rows[i].append(S1Workspace.Entry(position: Int32(p), value: value))
            if w.positionRows[p].last != Int32(i) { w.positionRows[p].append(Int32(i)) }
            w.rowCount[i] += 1
            w.colCount[p] += 1
            if value.magnitude > w.largest { w.largest = value.magnitude }
        }
    }
    return w
}

/// A repeatable generator (SplitMix64) of this file's matrices.
private struct S1Random {
    var state: UInt64
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
    mutating func below(_ n: Int) -> Int { Int(next() % UInt64(n)) }
}

/// Order m, `perRow` distinct positions in every row, small integer values (so updates cancel
/// often). With `diagonal` one of them is the row's own index.
private func s1Sparse(m: Int, perRow: Int, seed: UInt64, diagonal: Bool = true) -> S1Workspace {
    var random = S1Random(state: seed)
    var rows: [[(Int, Double)]] = []
    for i in 0..<m {
        var positions: Set<Int> = diagonal ? [i] : []
        while positions.count < min(perRow, m) { positions.insert(random.below(m)) }
        rows.append(positions.sorted().map { ($0, Double(1 + random.below(3)) * (random.below(2) == 0 ? 1 : -1)) })
    }
    return s1Built(m: m, rows)
}

/// The third line of the invariant: sized m, zero (a NaN is not zero), false and empty.
private func s1IsClear(_ w: S1Workspace) -> Bool {
    w.scatter.count == w.m && w.scatterMark.count == w.m && w.scatterLoaded.isEmpty
        && w.scatter.allSatisfy { $0 == 0 } && !w.scatterMark.contains(true)
}

/// Seconds of processor time of this thread: a loaded machine does not count.
private func s1ThreadSeconds() -> Double {
    Double(clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID)) / 1e9
}

private func s1Text(_ path: String) throws -> String {
    let root = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    return try String(contentsOf: root.appendingPathComponent(path), encoding: .utf8)
}

// MARK: - Findings

@Suite struct ReviewLU04Step1FindingTests {
    /// Finding 1 (low). The comment on `Workspace` opens its list with "The invariant between
    /// two pivots (group LU-02; `expectConsistent` of the tests)". Step LU-04.1 added a line
    /// to the list (`scatter` and `scatterMark` all zero and all false, `scatterLoaded` empty)
    /// and not the check: `expectConsistent` reads none of the three arrays (0 mentions), so
    /// a call of it says nothing about that line. Green when `expectConsistent` reads the
    /// arrays, or when the comment no longer names it as the check of the whole list.
    @Test func theNamedCheckOfTheInvariantReadsTheScatter() throws {
        let source = try s1Text("Sources/ZTronLPNumerics/SparseLU.swift")
        let tests = try s1Text("Tests/ZTronLPNumericsTests/SparseLUTests.swift")
        let start = try #require(tests.range(of: "private func expectConsistent("))
        let end = try #require(tests.range(of: "\n}\n", range: start.upperBound..<tests.endIndex))
        let body = tests[start.lowerBound..<end.lowerBound]
        let claims = source.contains("(group LU-02; `expectConsistent` of the tests):")
            && source.contains("/// - `scatter` and `scatterMark` are all zero and all false")
        let missing = ["scatter", "scatterMark", "scatterLoaded"].filter { !body.contains("workspace.\($0)") }
        #expect(!claims || missing.isEmpty, "expectConsistent does not read \(missing)")
    }
}

// MARK: - Confirmations

@Suite(.serialized) struct ReviewLU04Step1ConfirmationTests {
    /// `clearPivotRow()` walks what was loaded and nothing else (the row's words "walking the
    /// row, not m"): a value and a mark written by hand in a position that is not loaded are
    /// still there after it. Kills the mutant that clears by a walk over all m positions,
    /// which the group's suite lets pass.
    @Test func clearingTouchesOnlyTheLoadedPositions() {
        var w = s1Built(m: 6, [[(1, 2), (4, -3)], [], [], [], [], []])
        w.loadPivotRow(0)
        w.scatter[3] = 7
        w.scatterMark[3] = true
        w.clearPivotRow()
        #expect(w.scatter == [0, 0, 0, 7, 0, 0])
        #expect(w.scatterMark == [false, false, false, true, false, false])
        #expect(w.scatterLoaded == [])
    }

    /// 500 pairs of a load and a clear of rows of 3 entries cost the same at m = 20,000 as
    /// at m = 200, up to the memory: processor time of the thread, the best of 5. A pair that
    /// walked m would cost about 100 times as much; the bound is 15.
    @Test func aLoadAndAClearCostTheRowAndNotTheOrder() {
        func seconds(_ m: Int) -> Double {
            var w = s1Sparse(m: m, perRow: 3, seed: 41)
            var best = Double.infinity
            for _ in 0..<5 {
                let start = s1ThreadSeconds()
                for t in 0..<500 {
                    w.loadPivotRow(Int32((t * 37) % m))
                    w.clearPivotRow()
                }
                best = min(best, s1ThreadSeconds() - start)
            }
            #expect(s1IsClear(w))
            return best
        }
        let small = seconds(200)
        let large = seconds(20_000)
        print("LU-04.1 cost: 500 pairs at m = 200: \(small) s; at m = 20,000: \(large) s; ratio \(large / small)")
        #expect(large < 15 * small, "\(large) s at m = 20,000 against \(small) s at m = 200")
    }

    /// Values that are not finite are loaded as they are and leave nothing behind: a pivot row
    /// may hold them (an update can overflow, and only the pivot itself has to be finite), and
    /// a residue would reach every later row through `scatter[p] += value`.
    @Test func valuesThatAreNotFiniteLeaveNothingBehind() {
        let inf = Double.infinity
        var w = s1Built(m: 4, [[(0, .nan), (1, inf), (3, -inf)], [(0, 1), (1, 2), (3, 3)], [], []])
        w.loadPivotRow(0)
        #expect(w.scatter[0].isNaN && w.scatter[1] == inf && w.scatter[2] == 0 && w.scatter[3] == -inf)
        #expect(w.scatterMark == [true, true, false, true])
        w.loadPivotRow(1)
        #expect(w.scatter == [1, 2, 0, 3], "a load after a row that is not finite")
        w.loadPivotRow(0)
        w.clearPivotRow()
        #expect(s1IsClear(w))
    }

    /// A column that the basis names twice stands in two positions, not twice in one: no row
    /// of the build holds a position twice, and both positions are loaded.
    @Test func aColumnNamedTwiceIsLoadedInTwoPositions() {
        let a = SparseCSC.fromTriplets(
            rows: 3, cols: 2, [(0, 0, 2), (0, 0, 3), (1, 0, 4), (2, 1, 6), (0, 1, 7)])
        let lp = CompiledLP(
            a: a, c: [0, 0], xl: [0, 0], xu: [1, 1], rl: [0, 0, 0], ru: [1, 1, 1])
        var w = S1Workspace(basic: [0, 1, 0], lp: lp)
        for row in w.rows { #expect(Set(row.map(\.position)).count == row.count) }
        w.loadPivotRow(0)
        #expect(w.scatter == [5, 7, 5], "the doubled entry (0, 0) of the triplets is already one entry")
        #expect(w.scatterLoaded == [0, 1, 2])
        w.loadPivotRow(1)
        #expect(w.scatter == [4, 0, 4] && w.scatterLoaded == [0, 2])
    }

    /// The sum of a doubled position is what the update needs: a pivot row that holds position
    /// 1 twice (1.5 and 0.5, away from the pivot) leaves the Schur complement of the matrix
    /// `denseMatrix()` gives, with one fill entry and one update, not two of either. Two
    /// entries that add up to 0, and a stored zero, are marked and spread nothing, at a drop
    /// tolerance of 0 as well.
    @Test func theLoadedSumAndAMarkedZeroGiveTheSchurComplement() {
        for tolerance in [0, NumericsConstants.sparseLUDropTolerance] {
            var w = s1Built(
                m: 4,
                [
                    [(0, 2), (1, 1.5), (2, 0), (1, 0.5), (3, 1), (3, -1)],
                    [(0, 4), (1, 3)], [(0, 6)], [(1, 1), (2, 1), (3, 1)],
                ])
            #expect(w.denseMatrix()[0] == [2, 2, 0, 0])
            let done = w.eliminate(row: 0, position: 0, dropTolerance: tolerance)
            #expect(done)
            // Row 1: 3 − 2 · 2 = −1; row 2: 0 − 3 · 2 = −6 (fill).
            #expect(w.denseMatrix() == [[0, 0, 0, 0], [0, -1, 0, 0], [0, -6, 0, 0], [0, 1, 1, 1]])
            #expect(w.rows.map(\.count) == [0, 1, 1, 3] && w.rowCount == [0, 1, 1, 3])
            #expect(w.colCount == [0, 3, 1, 1])
            #expect(s1IsClear(w))
        }
    }

    /// The invariant's line on the scatter after every mutating call of the type, not only
    /// after a step that was taken: the seeding, both singleton pivots, a step that is taken,
    /// one that is refused, and `factorize`, on 60 sparse integer matrices (regular and
    /// singular ones, with cancellations) and on one that holds a NaN and an infinity.
    @Test func theScatterIsClearAfterEveryMutatingCall() {
        var steps = 0
        var short = 0
        for seed in 0..<60 {
            let m = 3 + seed % 14
            var start = s1Sparse(m: m, perRow: 2 + seed % 3, seed: UInt64(seed), diagonal: seed % 2 == 0)
            if seed == 59 {
                start.rows[0][0].value = .nan
                start.rows[1][0].value = .infinity
            }
            var wrong: [String] = []
            var w = start
            func check(_ what: String) { if !s1IsClear(w) { wrong.append(what) } }
            check("build")
            w.seedSingletonQueues()
            check("seedSingletonQueues")
            for p in 0..<m {
                w.pivotPositionSingleton(Int32(p))
                check("pivotPositionSingleton(\(p))")
                w.pivotRowSingleton(Int32(p))
                check("pivotRowSingleton(\(p))")
            }
            while let next = w.choosePivot(singularityTolerance: 0) {
                let refused = w.eliminate(row: next.row, position: next.position, floor: .infinity)
                if refused { wrong.append("a step below its floor was taken") }
                check("a refused step")
                guard w.eliminate(row: next.row, position: next.position) else { break }
                steps += 1
                check("step \(steps)")
                _ = w.runSingletons()
                check("runSingletons")
            }
            var whole = start
            let taken = whole.factorize(pivotThreshold: 0.1, dropTolerance: 1e-14, singularityTolerance: 1e-11)
            if taken < m { short += 1 }
            if !s1IsClear(whole) { wrong.append("factorize") }
            #expect(wrong == [], "matrix \(seed)")
        }
        #expect(steps > 60 && short > 0, "\(steps) steps, \(short) matrices short of m pivots")
    }
}
