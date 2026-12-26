// Review of group LU-02 (the singleton pivots of the sparse LU factorization), the whole group.
// `ReviewLU02FindingTests`: one test per finding, red while the finding stands.
// `ReviewLU02ConfirmationTests`: what the review checked and found sound that `SparseLUTests`
// does not pin, and the tests that kill the mutants the group's suite let pass.

import Foundation
import Testing
import ZTronLPCore
@testable import ZTronLPNumerics
import ZTronLPTestSupport

private typealias ReviewWorkspace = SparseLU.Workspace

// MARK: - Helpers of this file

/// A workspace written from dense rows: the nonzeros as entries (ascending position in a row,
/// ascending row in a position's list), counts and `largest` as `init(basic:lp:)` fills them.
private func reviewBuilt(_ dense: [[Double]]) -> ReviewWorkspace {
    let m = dense.count
    var built = ReviewWorkspace(m: m)
    for i in 0..<m {
        for p in 0..<m where dense[i][p] != 0 {
            built.rows[i].append(ReviewWorkspace.Entry(position: Int32(p), value: dense[i][p]))
            built.positionRows[p].append(Int32(i))
            built.rowCount[i] += 1
            built.colCount[p] += 1
            built.largest = max(built.largest, dense[i][p].magnitude)
        }
    }
    return built
}

/// The dense basis matrix as rows.
private func reviewDense(_ basic: [Int32], _ lp: CompiledLP) -> [[Double]] {
    let b = basisMatrix(basic, lp)
    return (0..<lp.m).map { i in (0..<lp.m).map { b[i, $0] } }
}

/// A random entry: magnitude 10^u with u uniform in `exponents`, random sign.
private func reviewEntry(_ rng: inout SeededGenerator, exponents: ClosedRange<Double>) -> Double {
    let magnitude = pow(10, rng.uniform(in: exponents))
    return rng.chance(0.5) ? magnitude : -magnitude
}

/// A lower triangle of order m (nonzero diagonal, each entry below it with probability
/// `density`), bordered by `block` dense rows and positions at the end (the border full with
/// probability `border`), rows and positions shuffled.
private func reviewTriangle(
    order m: Int, block: Int, density: Double, border: Double, exponents: ClosedRange<Double>, seed: UInt64
) -> [[Double]] {
    var rng = SeededGenerator(seed: seed)
    let n = m + block
    var dense = [[Double]](repeating: [Double](repeating: 0, count: n), count: n)
    for i in 0..<m {
        for p in 0...i where p == i || rng.chance(density) { dense[i][p] = reviewEntry(&rng, exponents: exponents) }
    }
    for b in m..<n {
        for p in 0..<n where p >= m || rng.chance(border) { dense[b][p] = reviewEntry(&rng, exponents: exponents) }
    }
    for i in 0..<m {
        for q in m..<n where rng.chance(border) { dense[i][q] = reviewEntry(&rng, exponents: exponents) }
    }
    let rowOf = (0..<n).shuffled(using: &rng)
    let positionOf = (0..<n).shuffled(using: &rng)
    var shuffled = dense
    for i in 0..<n { for p in 0..<n { shuffled[rowOf[i]][positionOf[p]] = dense[i][p] } }
    return shuffled
}

/// A random sparse matrix with a nonzero entry in each (i, σ(i)), each other entry with
/// probability `density`.
private func reviewSparse(order m: Int, density: Double, exponents: ClosedRange<Double>, seed: UInt64) -> [[Double]] {
    var rng = SeededGenerator(seed: seed)
    let sigma = (0..<m).shuffled(using: &rng)
    var dense = [[Double]](repeating: [Double](repeating: 0, count: m), count: m)
    for i in 0..<m {
        for p in 0..<m where p == sigma[i] || rng.chance(density) { dense[i][p] = reviewEntry(&rng, exponents: exponents) }
    }
    return dense
}

/// The matrices of the review: (label, dense B, a workspace of it).
private func reviewMatrices() -> [(label: String, dense: [[Double]], workspace: ReviewWorkspace)] {
    var all: [(label: String, dense: [[Double]], workspace: ReviewWorkspace)] = []
    func add(_ label: String, _ dense: [[Double]]) { all.append((label, dense, reviewBuilt(dense))) }
    for (index, m) in [1, 2, 3, 7, 20, 61, 120].enumerated() {
        for (variant, exponents) in [0.0...0.0, -1.0...1.0, -8.0...8.0].enumerated() {
            let seed = UInt64(9000 + 10 * index + variant)
            add("triangle m=\(m) e=\(exponents)", reviewTriangle(order: m, block: 0, density: 0.3, border: 0, exponents: exponents, seed: seed))
            add("triangle m=\(m)+4 e=\(exponents)", reviewTriangle(order: m, block: 4, density: 0.2, border: 0.6, exponents: exponents, seed: seed &+ 1))
            add("triangle m=\(m)+2 full border e=\(exponents)", reviewTriangle(order: m, block: 2, density: 0.5, border: 1, exponents: exponents, seed: seed &+ 2))
            add("sparse m=\(m) e=\(exponents)", reviewSparse(order: m, density: 2.0 / Double(m + 1), exponents: exponents, seed: seed &+ 3))
        }
    }
    // The family of the suite, a column named twice, stored zeros, 1 × 1 and m = 0.
    let sizes: [(Int, Double)] = [(4, 0.5), (12, 0.05), (12, 0.9), (40, 0.1), (40, 0.6), (90, 0.03), (90, 0.3), (160, 0.02), (160, 0.15)]
    for (m, density) in sizes {
        for trial in 0..<4 {
            let seed = UInt64(m * 1000 + trial)
            let lp = matrixLP(rows: m, density: density, seed: seed)
            let basic = mixedBasis(lp, structural: [1.0, 0.7, 0.4, 0.1][trial], seed: seed &+ 7)
            all.append(("mixedBasis m=\(m) d=\(density) t=\(trial)", reviewDense(basic, lp), ReviewWorkspace(basic: basic, lp: lp)))
        }
    }
    for seed in UInt64(1)...UInt64(6) {
        let lp = matrixLP(rows: 30, density: 0.04 * Double(seed), seed: seed)
        var basic = mixedBasis(lp, structural: 0.6, seed: seed)
        basic[29] = basic[3]
        basic[17] = basic[3]
        if seed > 3 { basic[5] = Int32(lp.n + 9); basic[11] = Int32(lp.n + 9) }
        all.append(("column twice seed=\(seed)", reviewDense(basic, lp), ReviewWorkspace(basic: basic, lp: lp)))
    }
    let a = SparseCSC(rows: 3, cols: 3, colStart: [0, 3, 5, 7], rowIndex: [0, 1, 2, 0, 1, 1, 2], values: [4, 0, -0.0, 0, 3, 2, 5])
    let zeros = CompiledLP(a: a, c: [0, 0, 0], xl: [0, 0, 0], xu: [inf, inf, inf], rl: [0, 0, 0], ru: [1, 1, 1])
    all.append(("stored zeros", reviewDense([0, 1, 2], zeros), ReviewWorkspace(basic: [0, 1, 2], lp: zeros)))
    all.append(("stored zeros with a logical", reviewDense([0, 4, 2], zeros), ReviewWorkspace(basic: [0, 4, 2], lp: zeros)))
    add("1 x 1", [[-7]])
    add("1 x 1 tiny", [[1e-300]])
    add("1 x 1 empty", [[0]])
    add("m = 0", [])
    return all
}

/// What the singleton phase must leave, read against B itself. Values are never computed by
/// a singleton pivot (only the multipliers are), so everything but the multipliers is exact.
private func reviewProblems(_ w: ReviewWorkspace, _ b: [[Double]], floor: Double) -> [String] {
    let m = w.m
    var wrong: [String] = []
    var stepOfRow = [Int](repeating: Int.max, count: m)
    var stepOfPosition = [Int](repeating: Int.max, count: m)
    for (t, pivot) in w.pivots.enumerated() {
        stepOfRow[Int(pivot.row)] = t
        stepOfPosition[Int(pivot.position)] = t
    }
    // The active part: B over the active rows and positions, entry for entry, in `rows`.
    var held = [Int](repeating: 0, count: m)
    for i in 0..<m {
        if w.rowCount[i] != w.rows[i].count { wrong.append("rowCount of row \(i)") }
        var seen = Set<Int32>()
        for entry in w.rows[i] {
            let p = Int(entry.position)
            held[p] += 1
            if !seen.insert(entry.position).inserted { wrong.append("row \(i) holds position \(p) twice") }
            if !w.rowActive[i] || !w.positionActive[p] { wrong.append("entry (\(i), \(p)) is not in the active part") }
            if entry.value != b[i][p] { wrong.append("entry (\(i), \(p)) changed") }
            if !w.positionRows[p].contains(Int32(i)) { wrong.append("row \(i) missing from the list of \(p)") }
        }
        if w.rowActive[i] {
            let expected = (0..<m).count { w.positionActive[$0] && b[i][$0] != 0 }
            if expected != w.rows[i].count { wrong.append("row \(i) lost or gained an entry") }
        }
    }
    for p in 0..<m where w.colCount[p] != held[p] { wrong.append("colCount of position \(p)") }
    if w.lEtas.count != w.pivots.count || w.uRows.count != w.pivots.count {
        wrong.append("records: \(w.pivots.count) pivots, \(w.lEtas.count) etas, \(w.uRows.count) U rows")
        return wrong
    }
    if w.rowActive.count(where: { !$0 }) != w.pivots.count || w.positionActive.count(where: { !$0 }) != w.pivots.count {
        wrong.append("a flag without a pivot")
    }
    if Set(w.pivots.map(\.row)).count != w.pivots.count || Set(w.pivots.map(\.position)).count != w.pivots.count {
        wrong.append("a row or a position pivoted twice")
    }
    for (t, pivot) in w.pivots.enumerated() {
        let r = Int(pivot.row)
        let p = Int(pivot.position)
        if w.rowActive[r] || w.positionActive[p] { wrong.append("pivot \(t) still active") }
        if pivot.value != b[r][p] || pivot.value == 0 || !(pivot.value.magnitude >= floor) {
            wrong.append("pivot \(t): value \(pivot.value), B has \(b[r][p]), floor \(floor)")
        }
        // U: row r over the positions not pivoted before t, exactly, the pivot among them.
        let expectedU = (0..<m).filter { b[r][$0] != 0 && stepOfPosition[$0] >= t }
        let uPositions = w.uRows[t].map { Int($0.position) }
        if uPositions.sorted() != expectedU { wrong.append("U row \(t): positions \(uPositions), expected \(expectedU)") }
        if w.uRows[t].contains(where: { $0.value != b[r][Int($0.position)] }) { wrong.append("U row \(t): a value") }
        // L: the rows not pivoted before t with an entry in p, each with B[k][p] / pivot.
        let eta = w.lEtas[t]
        if eta.pivotRow != pivot.row || eta.rows.count != eta.multipliers.count { wrong.append("eta \(t): shape") }
        let lone = w.uRows[t].count == 1
        let expectedL = lone ? (0..<m).filter { $0 != r && b[$0][p] != 0 && stepOfRow[$0] > t } : []
        if eta.rows.map({ Int($0) }).sorted() != expectedL { wrong.append("eta \(t): rows \(eta.rows), expected \(expectedL)") }
        for (k, multiplier) in zip(eta.rows, eta.multipliers) where multiplier != b[Int(k)][p] / pivot.value {
            wrong.append("eta \(t): multiplier of row \(k)")
        }
    }
    return wrong
}

/// E1 read backwards: every row of B from the active rows, the multipliers and the U rows.
private func reviewRecovered(_ w: ReviewWorkspace) -> [[Double]] {
    var recovered = w.denseMatrix()
    for (t, pivot) in w.pivots.enumerated() {
        let eta = w.lEtas[t]
        for entry in w.uRows[t] {
            let p = Int(entry.position)
            recovered[Int(pivot.row)][p] += entry.value
            for (k, multiplier) in zip(eta.rows, eta.multipliers) { recovered[Int(k)][p] += multiplier * entry.value }
        }
    }
    return recovered
}

/// The run of `runSingletons` replayed through the two primitives, with `afterEach` called
/// after every pivot with the workspace before and after it. `rowsFirst` swaps the order.
private func reviewDrive(
    _ w: inout ReviewWorkspace, tolerance: Double = NumericsConstants.sparseLUSingularityTolerance, rowsFirst: Bool = false,
    afterEach: (ReviewWorkspace, ReviewWorkspace, Bool) -> Void = { _, _, _ in }
) -> Int {
    let floor = tolerance * w.largest
    var nextPosition = 0
    var nextRow = 0
    var taken = 0
    while true {
        let positionLeft = nextPosition < w.positionQueue.count
        let rowLeft = nextRow < w.rowQueue.count
        if !positionLeft && !rowLeft { break }
        let before = w
        if (rowsFirst && rowLeft) || !positionLeft {
            let i = w.rowQueue[nextRow]
            nextRow += 1
            if w.pivotRowSingleton(i, floor: floor) { taken += 1; afterEach(before, w, true) }
        } else {
            let p = w.positionQueue[nextPosition]
            nextPosition += 1
            if w.pivotPositionSingleton(p, floor: floor) { taken += 1; afterEach(before, w, false) }
        }
    }
    w.positionQueue.removeAll()
    w.rowQueue.removeAll()
    return taken
}

/// A correct alternation of §5.2's phase 1, written apart: while an active position or row has
/// one active entry that may be a pivot, pivot on it. Returns the pivoted rows and positions.
private func reviewPeel(_ b: [[Double]], floor: Double) -> (rows: Set<Int>, positions: Set<Int>) {
    let m = b.count
    var rowActive = [Bool](repeating: true, count: m)
    var positionActive = [Bool](repeating: true, count: m)
    func ok(_ v: Double) -> Bool { v != 0 && v.magnitude >= floor }
    var progress = true
    while progress {
        progress = false
        for p in 0..<m where positionActive[p] {
            let rows = (0..<m).filter { rowActive[$0] && b[$0][p] != 0 }
            if rows.count == 1 && ok(b[rows[0]][p]) { rowActive[rows[0]] = false; positionActive[p] = false; progress = true }
        }
        for i in 0..<m where rowActive[i] {
            let positions = (0..<m).filter { positionActive[$0] && b[i][$0] != 0 }
            if positions.count == 1 && ok(b[i][positions[0]]) { rowActive[i] = false; positionActive[positions[0]] = false; progress = true }
        }
    }
    return (Set((0..<m).filter { !rowActive[$0] }), Set((0..<m).filter { !positionActive[$0] }))
}

/// The best of three times of `body`, in seconds.
private func reviewBestOfThree(_ body: () -> Void) -> Double {
    var best = Double.infinity
    for _ in 0..<3 {
        let start = DispatchTime.now().uptimeNanoseconds
        body()
        best = min(best, Double(DispatchTime.now().uptimeNanoseconds - start) / 1e9)
    }
    return best
}

/// An LP-like basis of order d + 2, built entry by entry: rows 0 … d−1 hold one entry each
/// (a row whose other basic columns are absent: a bound written as a row, a row whose slack
/// is not basic), in positions π(0) … π(d−1) of a seeded permutation π; rows d and d+1 are two
/// dense rows (a budget, a cardinality row) with an entry in every position; positions π(d)
/// and π(d+1) are a 2 × 2 block in the dense rows. No position is a singleton, so the row
/// singletons take π(0) … π(d−1), each removing one entry from each dense row, found at a
/// random place in it. Nonzeros: 3d + 4.
private func reviewBudgetRows(_ d: Int, seed: UInt64) -> ReviewWorkspace {
    var rng = SeededGenerator(seed: seed)
    let n = d + 2
    let pi = (0..<n).shuffled(using: &rng)
    var w = ReviewWorkspace(m: n)
    for j in 0..<d {
        w.rows[j] = [ReviewWorkspace.Entry(position: Int32(pi[j]), value: 2)]
        w.positionRows[pi[j]].append(Int32(j))
    }
    for q in 0..<n {
        let one = q == pi[d + 1] ? 3.0 : 1.0
        w.rows[d].append(ReviewWorkspace.Entry(position: Int32(q), value: one))
        w.rows[d + 1].append(ReviewWorkspace.Entry(position: Int32(q), value: q % 2 == 0 ? 1 : -1))
        w.positionRows[q].append(Int32(d))
        w.positionRows[q].append(Int32(d + 1))
    }
    for i in 0..<n { w.rowCount[i] = w.rows[i].count }
    for q in 0..<n { w.colCount[q] = w.positionRows[q].count }
    w.largest = 3
    return w
}

/// The root of the package: the file is `Tests/ZTronLPNumericsTests/ReviewLU02Tests.swift`.
private func reviewRoot() -> URL {
    URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
}

/// The line of the specification that starts with `| <name> |`.
private func reviewSpecificationRow(_ name: String) throws -> String? {
    let spec = try String(contentsOf: reviewRoot().appendingPathComponent("SPECIFICATION-v0.2.md"), encoding: .utf8)
    return spec.split(separator: "\n").first { $0.hasPrefix("| \(name) |") }.map(String.init)
}

// MARK: - Findings

@Suite struct ReviewLU02FindingTests {
    /// Finding 1 (medium, cost; the author's F1, measured): §5.2 says the singleton phase runs
    /// "in O(nonzeros)". The values live in the rows alone, so each multiplier of a row singleton
    /// costs a search of the other row (`firstIndex`) and a shift (`remove(at:)`): a row of
    /// length L hit by L row singletons costs L² instead of L. On the LP-like basis of
    /// `reviewBudgetRows` (two dense rows, every other row a singleton) the nonzeros grow by 4
    /// from d = 1,000 to d = 4,000 and the entries visited by 16 (1.0 million to 16 million,
    /// counted with a scratch counter, since removed). Red: the time grows by more than 16 in
    /// debug where a linear phase grows by 4; the bound is 8 (twice the growth of the
    /// nonzeros, best of three on each side, so a loaded machine moves both times).
    @Test func rowSingletonsCostTheSquareOfALongRow() {
        func time(_ d: Int) -> Double {
            let fresh = reviewBudgetRows(d, seed: 11)
            return reviewBestOfThree {
                var w = fresh
                w.seedSingletonQueues()
                let taken = w.runSingletons()
                #expect(taken == d, "d = \(d): every row singleton is taken")
            }
        }
        let small = time(1000)
        let large = time(4000)
        let ratio = large / small
        #expect(ratio <= 8, "nonzeros × 4, time × \(ratio) (\(small) s to \(large) s): the singleton phase is not O(nonzeros)")
    }

    /// Finding 2 (low, wording of the specification): row LU-02.5 says "drain both queues
    /// (positions first, lower index first, …)". The code takes each queue first in, first out
    /// (the author's open choice 4): on the 4 × 4 of `theQueuesDrainPositionsFirstInTheOrderQueued`
    /// position 3 is taken before position 2 while both wait in the queue. The built reading is
    /// sound (no heap, the same pivots found); the row should say it. Red while the row's words
    /// stand: 1 issue.
    @Test func rowLU025SaysLowerIndexFirstWhereTheQueuesAreFirstInFirstOut() throws {
        let row = try reviewSpecificationRow("LU-02.5")
        #expect(row != nil, "row LU-02.5 not found")
        #expect(row?.contains("lower index first") == false,
                "LU-02.5 says lower index first; runSingletons takes each queue in the order it was filled")
    }

    /// Finding 3 (low, a contract the next row does not state; the author's open choice 5):
    /// `runSingletons()` does not seed, and row LU-04.5 ("alternate `runSingletons()` with
    /// `choosePivot` and `eliminate`") does not name `seedSingletonQueues()`. Read as written,
    /// the first run takes nothing: every pivot of the all-logical basis would go through the
    /// pivot search, an O(active) scan each (O(m²) in all instead of O(m)), and row singletons
    /// would meet the threshold. Red while neither is repaired: 0 pivots for m = 25, and the
    /// row does not name the seeding (1 issue).
    @Test func aRunThatWasNotSeededTakesNothingAndRowLU045DoesNotSaySeed() throws {
        let lp = matrixLP(rows: 25, density: 0.3, seed: 1)
        var w = ReviewWorkspace(basic: (0..<lp.m).map { Int32(lp.n + $0) }, lp: lp)
        let taken = w.runSingletons()
        let row = try reviewSpecificationRow("LU-04.5")
        #expect(row != nil, "row LU-04.5 not found")
        let rowSeeds = row?.contains("seedSingletonQueues") ?? false
        #expect(taken == lp.m || rowSeeds, "an unseeded run took \(taken) of \(lp.m) singletons, and LU-04.5 does not say to seed")
    }
}

// MARK: - Confirmations

@Suite struct ReviewLU02ConfirmationTests {
    /// Judge-first 1 and 4: on matrices of my own (permuted triangles, triangles bordered by a
    /// dense block, random sparse matrices, entries from 1 to 10^±8, the `mixedBasis` family, a
    /// column named twice or three times, stored zeros, 1 × 1, m = 0), the run replayed through
    /// the primitives equals `runSingletons`; after every pivot (m ≤ 64) and at the end the
    /// active part is B over the active rows and positions, entry for entry; every U row is
    /// its row of B over the positions not pivoted before it; every eta holds B[k][p] / pivot
    /// for exactly the rows not pivoted before it; no pivot is 0 or below the floor; the rows
    /// of B come back to 1e-12 relative, entry by entry; and the pivots found are exactly those
    /// of a correct alternation written apart (`reviewPeel`).
    @Test func theFactorsAreBOnMatricesOfMyOwn() {
        let matrices = reviewMatrices()
        #expect(matrices.count > 120)
        var rowPivots = 0
        var positionPivots = 0
        var leftActive = 0
        for (label, b, workspace) in matrices {
            let m = workspace.m
            let floor = NumericsConstants.sparseLUSingularityTolerance * workspace.largest
            var replayed = workspace
            replayed.seedSingletonQueues()
            let taken = reviewDrive(&replayed) { _, after, _ in
                if m <= 64 {
                    let problems = reviewProblems(after, b, floor: floor)
                    #expect(problems.isEmpty, "\(label), after pivot \(after.pivots.count): \(problems.prefix(3))")
                }
            }
            var run = workspace
            run.seedSingletonQueues()
            let ran = run.runSingletons()
            #expect(ran == taken, "\(label): runSingletons and the replay")
            #expect(run.pivots.map { [$0.row, $0.position] } == replayed.pivots.map { [$0.row, $0.position] }, "\(label): the same pivots")
            let problems = reviewProblems(run, b, floor: floor)
            #expect(problems.isEmpty, "\(label): \(problems.prefix(3))")
            var worst = 0.0
            let recovered = reviewRecovered(run)
            for i in 0..<m {
                for p in 0..<m {
                    let error = (recovered[i][p] - b[i][p]).magnitude
                    if error > 1e-12 * b[i][p].magnitude || (b[i][p] == 0 && error != 0) { worst = max(worst, error) }
                }
            }
            #expect(worst == 0, "\(label): rows of B recovered (worst \(worst))")
            let peeled = reviewPeel(b, floor: floor)
            #expect(Set(run.pivots.map { Int($0.row) }) == peeled.rows, "\(label): the rows a correct alternation pivots")
            #expect(Set(run.pivots.map { Int($0.position) }) == peeled.positions, "\(label): the positions it pivots")
            rowPivots += run.lEtas.count(where: { !$0.rows.isEmpty })
            positionPivots += run.uRows.count(where: { $0.count > 1 })
            leftActive += m - ran
        }
        #expect(rowPivots > 50 && positionPivots > 500 && leftActive > 50, "the matrices reach every kind: \(rowPivots), \(positionPivots), \(leftActive)")
    }

    /// Judge-first 4: a row pivot lowers no count but those of its own position's rows and
    /// queues no position; a position pivot lowers no count but those of its own row's
    /// positions and queues no row. So neither kind makes a singleton of the other, and
    /// draining the rows first finds the same rows and positions as draining the positions first.
    @Test func neitherKindOfPivotMakesASingletonOfTheOther() {
        var rowSteps = 0
        var positionSteps = 0
        for (label, b, workspace) in reviewMatrices() {
            var w = workspace
            w.seedSingletonQueues()
            _ = reviewDrive(&w) { before, after, byRow in
                let pivot = after.pivots.last!
                if byRow {
                    rowSteps += 1
                    let others = (0..<after.m).filter { $0 != Int(pivot.position) && after.colCount[$0] != before.colCount[$0] }
                    #expect(others.isEmpty, "\(label): a row pivot changed colCount of \(others)")
                    #expect(after.positionQueue == before.positionQueue, "\(label): a row pivot queued a position")
                } else {
                    positionSteps += 1
                    let others = (0..<after.m).filter { $0 != Int(pivot.row) && after.rowCount[$0] != before.rowCount[$0] }
                    #expect(others.isEmpty, "\(label): a position pivot changed rowCount of \(others)")
                    #expect(after.rowQueue == before.rowQueue, "\(label): a position pivot queued a row")
                }
            }
            var rowsFirst = workspace
            rowsFirst.seedSingletonQueues()
            _ = reviewDrive(&rowsFirst, rowsFirst: true)
            #expect(Set(rowsFirst.pivots.map(\.row)) == Set(w.pivots.map(\.row)), "\(label): rows first, the same rows")
            #expect(Set(rowsFirst.pivots.map(\.position)) == Set(w.pivots.map(\.position)), "\(label): the same positions")
            _ = b
        }
        #expect(rowSteps > 50 && positionSteps > 1000, "\(rowSteps) row steps, \(positionSteps) position steps")
    }

    /// Judge-first 5: 20 shuffles of the entries inside every row and of every position's list
    /// give the same set of pivots (row, position, value) and factors that reconstruct B; the
    /// sequence may differ (rows shuffled alone: 273 of 2,640 in my probe), because the
    /// position queue follows the order of the pivot row's entries, as the doc comment of
    /// `positionQueue` says. On a singular basis (a column named twice) which of two twins is
    /// pivoted may change; the number of pivots does not.
    @Test func thePivotsDoNotDependOnTheOrderInsideARow() {
        for (label, b, workspace) in reviewMatrices() where workspace.m >= 2 && workspace.m <= 64 {
            var reference = workspace
            reference.seedSingletonQueues()
            _ = reference.runSingletons()
            let expected = Set(reference.pivots.map { "\($0.row) \($0.position) \($0.value)" })
            var rng = SeededGenerator(seed: UInt64(workspace.m) &* 31 &+ 5)
            for shuffle in 0..<20 {
                var w = workspace
                for i in 0..<w.m { w.rows[i].shuffle(using: &rng) }
                for p in 0..<w.m { w.positionRows[p].shuffle(using: &rng) }
                w.seedSingletonQueues()
                _ = w.runSingletons()
                // A singular basis (a column named twice) may pivot the other of two twins.
                if label.hasPrefix("column twice") {
                    #expect(w.pivots.count == reference.pivots.count, "\(label), shuffle \(shuffle): the number of pivots")
                } else {
                    #expect(Set(w.pivots.map { "\($0.row) \($0.position) \($0.value)" }) == expected, "\(label), shuffle \(shuffle)")
                }
                let recovered = reviewRecovered(w)
                var worst = 0.0
                for i in 0..<w.m { for p in 0..<w.m { worst = max(worst, (recovered[i][p] - b[i][p]).magnitude / max(b[i][p].magnitude, 1e-300)) } }
                #expect(worst <= 1e-12, "\(label), shuffle \(shuffle): rows recovered")
            }
        }
    }

    /// The floor of `runSingletons` is relative to the largest entry of B (kills mutant M8, an
    /// absolute floor): a matrix scaled by 1e-12 is all singletons; beside an entry of 1e6 a
    /// singleton of 1e-6 (1e-12 relative) is refused, and taken at tolerance 1e-13.
    @Test func theFloorIsRelativeToTheLargestEntryOfB() {
        let scaled = [[2e-12, 0, 0], [1e-12, 3e-12, 0], [0, 4e-12, 5e-12]]
        var small = reviewBuilt(scaled)
        small.seedSingletonQueues()
        #expect(small.runSingletons() == 3)
        var mixed = reviewBuilt([[1e6, 0], [0, 1e-6]])
        mixed.seedSingletonQueues()
        #expect(mixed.runSingletons() == 1)
        #expect(mixed.positionActive == [false, true] && mixed.rowActive == [false, true])
        var loose = reviewBuilt([[1e6, 0], [0, 1e-6]])
        loose.seedSingletonQueues()
        #expect(loose.runSingletons(singularityTolerance: 1e-13) == 2)
    }

    /// Open choice 1: "below" is strict, and `DenseLUBasis` refuses at equality. Visible only
    /// when an entry is exactly the tolerance times the largest: diag(1, 1e-11) is two singleton
    /// pivots here, and `.singular` for `DenseLUBasis` with the same tolerance.
    @Test func anEntryAtTheToleranceIsAPivotWhereDenseLUBasisRefusesIt() {
        let a = SparseCSC(rows: 2, cols: 2, colStart: [0, 1, 2], rowIndex: [0, 1], values: [1, 1e-11])
        let lp = CompiledLP(a: a, c: [0, 0], xl: [0, 0], xu: [inf, inf], rl: [0, 0], ru: [1, 1])
        var w = ReviewWorkspace(basic: [0, 1], lp: lp)
        w.seedSingletonQueues()
        #expect(w.runSingletons() == 2)
        var dense = DenseLUBasis(singularityTolerance: NumericsConstants.sparseLUSingularityTolerance)
        var refused = false
        do { try dense.refactor(basic: [0, 1], lp: lp) } catch { refused = true }
        #expect(refused, "DenseLUBasis refuses a pivot at the tolerance")
    }

    /// Open choice 2: a row singleton has no threshold, and the floor bounds its multipliers
    /// by 1 / singularityTolerance = 1e11 relative to the largest entry: reached by a row
    /// singleton of 1e-11 beside an entry of 1. On the `mixedBasis` family the worst multiplier
    /// is 0.219 (a dominant entry of 4 to 9 over entries of at most 1). The singleton removes
    /// the entry and changes nothing else (E4), so the large multiplier brings no growth.
    @Test func theWorstMultiplierIsTheReciprocalOfTheTolerance() {
        var w = reviewBuilt([[1e-11, 0, 0], [1, 1, 0.5], [-1, 0.5, 1]])
        w.seedSingletonQueues()
        #expect(w.positionQueue.isEmpty && w.rowQueue == [0])
        #expect(w.runSingletons() == 1)
        #expect(w.lEtas.first?.multipliers == [1 / 1e-11, -1 / 1e-11])
        #expect(w.uRows.map { $0.map(\.value) } == [[1e-11]])
        #expect(w.denseMatrix() == [[0, 0, 0], [0, 1, 0.5], [0, 0.5, 1]], "nothing but the column changes")
        var worst = 0.0
        for (label, _, workspace) in reviewMatrices() where label.hasPrefix("mixedBasis") {
            var run = workspace
            run.seedSingletonQueues()
            _ = run.runSingletons()
            for eta in run.lEtas { for x in eta.multipliers { worst = max(worst, x.magnitude) } }
        }
        #expect(worst > 0.1 && worst <= 0.25, "worst multiplier of the family: \(worst)")
    }
}
