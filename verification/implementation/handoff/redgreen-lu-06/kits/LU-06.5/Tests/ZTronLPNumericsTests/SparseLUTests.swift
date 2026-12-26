// Specification v0.2 §5.2, group LU-01: the active matrix of the sparse LU factorization, built
// from a basis. `Workspace` and `Entry` are internal, so this file reaches them with a testable
// import (the other suites of the target use the public interface only).

import Testing
import ZTronLPCore
@testable import ZTronLPNumerics
import ZTronLPTestSupport

private typealias Workspace = SparseLU.Workspace

@Suite struct SparseLUTests {
    // MARK: LU-01.1

    @Test func aFreshWorkspaceIsEmpty() {
        let workspace = Workspace(m: 4)
        #expect(workspace.m == 4)
        #expect(workspace.rows.count == 4)
        #expect(workspace.positionRows.count == 4)
        #expect(workspace.rows.allSatisfy { $0.isEmpty })
        #expect(workspace.positionRows.allSatisfy { $0.isEmpty })
        #expect(SparseLU(m: 4).m == 4)
    }

    // MARK: LU-01.2

    @Test func structuralColumnsFillTheWorkspace() {
        let cases = mixedBasisCases().filter { $0.structural == 1 }
        #expect(cases.count == 9)
        for (label, _, lp, basic) in cases {
            #expect(basic.allSatisfy { Int($0) < lp.n }, "\(label): the basis is all structural")
            let workspace = Workspace(basic: basic, lp: lp)
            expectReproducesBasisMatrix(workspace, basic: basic, lp: lp, label)
            let stored = basic.reduce(0) { $0 + lp.a.count(inColumn: Int($1)) }
            #expect(workspace.rows.reduce(0) { $0 + $1.count } == stored, "\(label): entries in the rows")
            #expect(workspace.positionRows.reduce(0) { $0 + $1.count } == stored, "\(label): entries by position")
        }
    }

    /// An open point of the rows: a basis that names a column twice is the caller's error; the
    /// workspace copies the column into both positions and does not crash.
    @Test func aStructuralColumnNamedTwiceIsCopiedTwice() {
        let lp = matrixLP(rows: 6, density: 0.5, seed: 2)
        let basic: [Int32] = [0, 1, 2, 3, 4, 0]
        let workspace = Workspace(basic: basic, lp: lp)
        expectReproducesBasisMatrix(workspace, basic: basic, lp: lp, "column 0 twice")
        #expect(workspace.positionRows[0] == workspace.positionRows[5])
        #expect(!workspace.positionRows[5].isEmpty)
    }

    /// An open point of the rows: a zero that `lp.a` stores (either sign) is not an entry.
    @Test func aStoredZeroIsNotAnEntry() {
        let a = SparseCSC(rows: 2, cols: 2, colStart: [0, 2, 4], rowIndex: [0, 1, 0, 1], values: [3, 0, -0.0, 5])
        let lp = CompiledLP(a: a, c: [0, 0], xl: [0, 0], xu: [inf, inf], rl: [0, 0], ru: [1, 1])
        let workspace = Workspace(basic: [0, 1], lp: lp)
        expectReproducesBasisMatrix(workspace, basic: [0, 1], lp: lp, "stored zeros")
        #expect(workspace.rows.map { $0.map(\.position) } == [[0], [1]])
        #expect(workspace.rows.map { $0.map(\.value) } == [[3], [5]])
        #expect(workspace.positionRows == [[0], [1]])
    }

    // MARK: LU-01.3

    @Test func logicalColumnsAreMinusUnit() {
        // The all-logical basis, in order and reversed: m rows of one entry −1.
        let lp = matrixLP(rows: 25, density: 0.3, seed: 1)
        let m = lp.m
        let inOrder = (0..<m).map { Int32(lp.n + $0) }
        for (label, basic) in [("all logical", inOrder), ("all logical, reversed", Array(inOrder.reversed()))] {
            let workspace = Workspace(basic: basic, lp: lp)
            #expect(workspace.rows.count == m, "\(label)")
            #expect(workspace.rows.allSatisfy { $0.count == 1 && $0[0].value == -1 }, "\(label): one entry −1 per row")
            let positions = workspace.rows.map { $0.first.map { Int($0.position) } }
            let expected: [Int?] = (0..<m).map { row in basic.firstIndex(of: Int32(lp.n + row)) }
            #expect(positions == expected, "\(label): the position of each row's entry")
            #expect(workspace.positionRows == basic.map { [$0 - Int32(lp.n)] }, "\(label): one row per position")
            expectReproducesBasisMatrix(workspace, basic: basic, lp: lp, label)
        }
        // Every basis of the family.
        let cases = mixedBasisCases()
        #expect(cases.count == 36)
        #expect(cases.contains { c in c.basic.contains { Int($0) >= c.lp.n } && c.basic.contains { Int($0) < c.lp.n } })
        for (label, _, lp, basic) in cases {
            expectReproducesBasisMatrix(Workspace(basic: basic, lp: lp), basic: basic, lp: lp, label)
        }
    }

    /// The same open point as for a structural column: a logical column named twice is copied
    /// into both positions.
    @Test func aLogicalColumnNamedTwiceIsCopiedTwice() {
        let lp = matrixLP(rows: 4, density: 0.5, seed: 3)
        let logical = Int32(lp.n + 2)
        let basic: [Int32] = [logical, 1, logical, 3]
        let workspace = Workspace(basic: basic, lp: lp)
        expectReproducesBasisMatrix(workspace, basic: basic, lp: lp, "logical column of row 2 twice")
        #expect(workspace.positionRows[0] == [2])
        #expect(workspace.positionRows[2] == [2])
    }

    // MARK: LU-01.4

    @Test func countsMatchTheBasisMatrix() {
        for (label, _, lp, basic) in mixedBasisCases() {
            let workspace = Workspace(basic: basic, lp: lp)
            let b = basisMatrix(basic, lp)
            let m = lp.m
            let rowNonzeros = (0..<m).map { i in (0..<m).count { b[i, $0] != 0 } }
            let columnNonzeros = (0..<m).map { p in (0..<m).count { b[$0, p] != 0 } }
            #expect(workspace.rowCount == rowNonzeros, "\(label): rowCount")
            #expect(workspace.colCount == columnNonzeros, "\(label): colCount")
            #expect(workspace.rowCount == workspace.rows.map(\.count), "\(label): rowCount against the rows")
            #expect(workspace.colCount == workspace.positionRows.map(\.count), "\(label): colCount against the lists")
            let largest = b.storage.reduce(0) { max($0, abs($1)) }
            #expect(largest > 0, "\(label): the basis matrix has an entry")
            #expect(workspace.largest == largest, "\(label): largest")
        }
    }

    @Test func aFreshWorkspaceCountsNothing() {
        let workspace = Workspace(m: 4)
        #expect(workspace.rowCount == [0, 0, 0, 0])
        #expect(workspace.colCount == [0, 0, 0, 0])
        #expect(workspace.largest == 0)
    }

    /// An open point of the rows: a stored zero is not counted, so the counts are the nonzeros
    /// of `basisMatrix` and the lengths of the lists at the same time.
    @Test func theCountsLeaveOutAStoredZero() {
        let a = SparseCSC(rows: 2, cols: 2, colStart: [0, 2, 4], rowIndex: [0, 1, 0, 1], values: [3, 0, -0.0, -5])
        let lp = CompiledLP(a: a, c: [0, 0], xl: [0, 0], xu: [inf, inf], rl: [0, 0], ru: [1, 1])
        let workspace = Workspace(basic: [0, 1], lp: lp)
        #expect(workspace.rowCount == [1, 1])
        #expect(workspace.colCount == [1, 1])
        #expect(workspace.largest == 5)
    }

    /// An open point of the rows: `largest` is the largest magnitude as it is, however small;
    /// a logical column brings its 1.
    @Test func largestOfATinyBasisIsItsLargestMagnitude() {
        let a = SparseCSC(rows: 2, cols: 2, colStart: [0, 1, 2], rowIndex: [0, 1], values: [1e-300, -3e-300])
        let lp = CompiledLP(a: a, c: [0, 0], xl: [0, 0], xu: [inf, inf], rl: [0, 0], ru: [1, 1])
        #expect(Workspace(basic: [0, 1], lp: lp).largest == 3e-300)
        #expect(Workspace(basic: [0, 3], lp: lp).largest == 1)
        #expect(Workspace(basic: [0, 3], lp: lp).rowCount == [1, 1])
    }

    // MARK: LU-01.5

    @Test func anEmptyBasisBuildsAnEmptyWorkspace() {
        // No rows: with no column, and with three columns that have nowhere to put an entry.
        let noColumns = matrixLP(rows: 0, density: 0.5, seed: 1)
        let threeColumns = CompiledLP(
            a: SparseCSC(rows: 0, cols: 3), c: [0, 0, 0], xl: [0, 0, 0], xu: [inf, inf, inf], rl: [], ru: [])
        #expect(noColumns.m == 0 && noColumns.n == 0)
        #expect(threeColumns.m == 0 && threeColumns.n == 3)
        for (label, workspace) in [
            ("no column", Workspace(basic: [], lp: noColumns)), ("three columns", Workspace(basic: [], lp: threeColumns)),
            ("fresh", Workspace(m: 0)),
        ] {
            #expect(workspace.m == 0, "\(label)")
            #expect(workspace.rows.isEmpty, "\(label): rows")
            #expect(workspace.positionRows.isEmpty, "\(label): position lists")
            #expect(workspace.rowCount.isEmpty && workspace.colCount.isEmpty, "\(label): counts")
            #expect(workspace.largest == 0, "\(label): largest")
            #expect(workspace.denseMatrix().isEmpty, "\(label): the dense matrix")
        }
    }

    @Test func denseMatrixEqualsBasisMatrix() {
        for (label, _, lp, basic) in mixedBasisCases() {
            let dense = Workspace(basic: basic, lp: lp).denseMatrix()
            let b = basisMatrix(basic, lp)
            let m = lp.m
            #expect(dense.count == m, "\(label): rows of the dense matrix")
            #expect(dense.allSatisfy { $0.count == m }, "\(label): positions of the dense matrix")
            guard dense.count == m, dense.allSatisfy({ $0.count == m }) else { continue }
            var different = 0
            for i in 0..<m {
                for p in 0..<m where dense[i][p] != b[i, p] { different += 1 }
            }
            #expect(different == 0, "\(label): entries that differ from the basis matrix")
        }
    }

    /// The dense matrix is read from `rows` alone: entries in any order, zero where a row has
    /// none; entries of a row that name the same position (none in a workspace built from a
    /// basis) add up.
    @Test func denseMatrixReadsTheRowsAlone() {
        var workspace = Workspace(m: 3)
        workspace.rows[0] = [Workspace.Entry(position: 2, value: 2), Workspace.Entry(position: 0, value: -3)]
        workspace.rows[2] = [Workspace.Entry(position: 1, value: 1.5), Workspace.Entry(position: 1, value: 2)]
        #expect(workspace.denseMatrix() == [[-3, 0, 2], [0, 0, 0], [0, 3.5, 0]])
    }
}

// MARK: - The family and the comparison

/// The bases `randomBasesMatchDenseSolve` of `BasisFactorizationTests` factors: nine sizes and
/// densities, each with the structural shares 1.0, 0.7, 0.4 and 0.1, and the same seeds.
private func mixedBasisCases() -> [(label: String, structural: Double, lp: CompiledLP, basic: [Int32])] {
    let sizes: [(Int, Double)] = [
        (4, 0.5), (12, 0.05), (12, 0.9), (40, 0.1), (40, 0.6), (90, 0.03), (90, 0.3), (160, 0.02), (160, 0.15),
    ]
    var cases: [(label: String, structural: Double, lp: CompiledLP, basic: [Int32])] = []
    for (m, density) in sizes {
        for trial in 0..<4 {
            let seed = UInt64(m * 1000 + trial)
            let lp = matrixLP(rows: m, density: density, seed: seed)
            let share = [1.0, 0.7, 0.4, 0.1][trial]
            let basic = mixedBasis(lp, structural: share, seed: seed &+ 7)
            cases.append(("m=\(m) density=\(density) structural=\(share)", share, lp, basic))
        }
    }
    return cases
}

/// The workspace against `basisMatrix`, entry for entry: row i holds the nonzeros of row i of
/// B by ascending position, with their values exactly, and position p lists the rows of the
/// nonzeros of column p, ascending. One expectation per kind, naming the rows or positions
/// that differ.
private func expectReproducesBasisMatrix(
    _ workspace: Workspace, basic: [Int32], lp: CompiledLP, _ label: String,
    sourceLocation: SourceLocation = #_sourceLocation
) {
    let b = basisMatrix(basic, lp)
    let m = lp.m
    #expect(workspace.m == m, "\(label): m", sourceLocation: sourceLocation)
    guard workspace.rows.count == m, workspace.positionRows.count == m else {
        Issue.record("\(label): \(workspace.rows.count) rows and \(workspace.positionRows.count) position lists for m = \(m)", sourceLocation: sourceLocation)
        return
    }
    var wrongRows: [Int] = []
    var wrongPositions: [Int] = []
    for i in 0..<m {
        let expected = (0..<m).filter { b[i, $0] != 0 }
        let positions = workspace.rows[i].map { Int($0.position) }
        let values = workspace.rows[i].map(\.value)
        if positions != expected || values != expected.map({ b[i, $0] }) { wrongRows.append(i) }
    }
    for p in 0..<m {
        let expected = (0..<m).filter { b[$0, p] != 0 }
        if workspace.positionRows[p].map({ Int($0) }) != expected { wrongPositions.append(p) }
    }
    #expect(wrongRows == [], "\(label): rows that differ from the basis matrix", sourceLocation: sourceLocation)
    #expect(wrongPositions == [], "\(label): positions whose row list differs", sourceLocation: sourceLocation)
}

// MARK: - Group LU-02: singleton pivots (§5.2, phase 1)

extension SparseLUTests {
    // MARK: LU-02.1

    @Test func aFreshWorkspaceHasEverythingActive() {
        let cases = mixedBasisCases()
        #expect(cases.count == 36)
        for (label, _, lp, basic) in cases {
            let workspace = Workspace(basic: basic, lp: lp)
            let m = lp.m
            #expect(workspace.rowActive == [Bool](repeating: true, count: m), "\(label): every row is active")
            #expect(workspace.positionActive == [Bool](repeating: true, count: m), "\(label): every position is active")
            #expect(workspace.pivots.isEmpty, "\(label): no pivot")
            #expect(workspace.lEtas.isEmpty, "\(label): no eta")
            #expect(workspace.uRows.isEmpty, "\(label): no U row")
        }
        let fresh = Workspace(m: 4)
        #expect(fresh.rowActive == [true, true, true, true])
        #expect(fresh.positionActive == [true, true, true, true])
        #expect(fresh.pivots.isEmpty && fresh.lEtas.isEmpty && fresh.uRows.isEmpty)
        // The records the pivots will write.
        let pivot = Workspace.Pivot(row: 1, position: 2, value: 3)
        #expect(pivot.row == 1 && pivot.position == 2 && pivot.value == 3)
        let eta = Workspace.Eta(pivotRow: 1, rows: [2, 3], multipliers: [0.5, -2])
        #expect(eta.pivotRow == 1 && eta.rows == [2, 3] && eta.multipliers == [0.5, -2])
    }
}

/// A workspace written by hand from dense rows: the nonzeros of `dense` as entries (ascending
/// position in a row, ascending row in a position's list), with the counts and `largest` as
/// the initializer from a basis fills them. A zero of `dense` is no entry.
private func handBuilt(_ dense: [[Double]]) -> Workspace {
    let m = dense.count
    var built = Workspace(m: m)
    for i in 0..<m {
        for p in 0..<m where dense[i][p] != 0 {
            built.rows[i].append(Workspace.Entry(position: Int32(p), value: dense[i][p]))
            built.positionRows[p].append(Int32(i))
            built.rowCount[i] += 1
            built.colCount[p] += 1
            built.largest = max(built.largest, dense[i][p].magnitude)
        }
    }
    return built
}

extension SparseLUTests {
    // MARK: LU-02.2

    @Test func theQueuesHoldExactlyTheSingletons() {
        // A full lower triangle: row 0 and position 3 hold one entry each.
        var full = handBuilt([[2, 0, 0, 0], [1, 3, 0, 0], [4, 5, 6, 0], [7, 8, 9, 10]])
        #expect(full.rowCount == [1, 2, 3, 4] && full.colCount == [4, 3, 2, 1])
        #expect(full.positionQueue == [] && full.rowQueue == [], "nothing is queued before the seeding")
        full.seedSingletonQueues()
        #expect(full.positionQueue == [3])
        #expect(full.rowQueue == [0])
        // A sparser lower triangle: rows 0 and 1 hold one entry each, positions 0, 1, 2 two.
        var sparse = handBuilt([[2, 0, 0, 0], [0, 3, 0, 0], [4, 0, 6, 0], [0, 8, 9, 10]])
        #expect(sparse.rowCount == [1, 1, 2, 3] && sparse.colCount == [2, 2, 2, 1])
        sparse.seedSingletonQueues()
        #expect(sparse.positionQueue == [3])
        #expect(sparse.rowQueue == [0, 1])
        // Seeding again replaces the lists: nothing is queued twice.
        sparse.seedSingletonQueues()
        #expect(sparse.positionQueue == [3])
        #expect(sparse.rowQueue == [0, 1])
        // Only what is active is queued.
        sparse.rowActive[0] = false
        sparse.positionActive[3] = false
        sparse.seedSingletonQueues()
        #expect(sparse.positionQueue == [])
        #expect(sparse.rowQueue == [1])
    }

    @Test func theSeedingIsAscendingAndLeavesOutWhatIsNoSingleton() {
        // The all-logical basis reversed: every row and every position is a singleton.
        let lp = matrixLP(rows: 25, density: 0.3, seed: 1)
        let ascending = (0..<lp.m).map { Int32($0) }
        var logical = Workspace(basic: (0..<lp.m).reversed().map { Int32(lp.n + $0) }, lp: lp)
        logical.seedSingletonQueues()
        #expect(logical.positionQueue == ascending)
        #expect(logical.rowQueue == ascending)
        // A dense matrix has none; a row or a position with no entry is not one either.
        var dense = handBuilt([[1, 2, 3], [4, 5, 6], [7, 8, 10]])
        dense.seedSingletonQueues()
        #expect(dense.positionQueue == [] && dense.rowQueue == [])
        var holed = handBuilt([[0, 0, 0], [0, 5, 6], [0, 0, 10]])
        holed.seedSingletonQueues()
        #expect(holed.positionQueue == [1])
        #expect(holed.rowQueue == [2])
    }
}

/// The invariant of the workspace between two pivots, as `SparseLU.Workspace` states it: `rows`
/// holds the active entries and nothing else (a pivoted row is empty, no entry stands in a
/// pivoted position), both counts are the counts of those entries, a position's list names
/// every row that holds an entry in it (it may name more), and pivot t has its eta and its U
/// row with the pivot's own entry in it.
private func expectConsistent(
    _ workspace: Workspace, _ label: String, sourceLocation: SourceLocation = #_sourceLocation
) {
    let m = workspace.m
    var wrong: [String] = []
    var held = [Int](repeating: 0, count: m)
    for i in 0..<m {
        if workspace.rowCount[i] != workspace.rows[i].count { wrong.append("rowCount of row \(i)") }
        if !workspace.rowActive[i] && !workspace.rows[i].isEmpty { wrong.append("pivoted row \(i) holds entries") }
        for entry in workspace.rows[i] {
            let p = Int(entry.position)
            held[p] += 1
            if !workspace.positionActive[p] { wrong.append("row \(i) holds an entry in pivoted position \(p)") }
            if !workspace.positionRows[p].contains(Int32(i)) { wrong.append("row \(i) is not in the list of position \(p)") }
        }
    }
    for p in 0..<m where workspace.colCount[p] != held[p] { wrong.append("colCount of position \(p)") }
    let pivots = workspace.pivots
    if workspace.lEtas.count != pivots.count || workspace.uRows.count != pivots.count {
        wrong.append("\(pivots.count) pivots, \(workspace.lEtas.count) etas, \(workspace.uRows.count) U rows")
    } else {
        for (t, pivot) in pivots.enumerated() {
            if workspace.rowActive[Int(pivot.row)] || workspace.positionActive[Int(pivot.position)] {
                wrong.append("pivot \(t) left its row or its position active")
            }
            let eta = workspace.lEtas[t]
            if eta.pivotRow != pivot.row || eta.rows.count != eta.multipliers.count { wrong.append("eta \(t)") }
            let own = workspace.uRows[t].filter { $0.position == pivot.position }
            if own.count != 1 || own[0].value != pivot.value || pivot.value == 0 { wrong.append("U row \(t) and its pivot") }
        }
    }
    if Set(pivots.map(\.row)).count != pivots.count || Set(pivots.map(\.position)).count != pivots.count {
        wrong.append("a row or a position pivoted twice")
    }
    if workspace.rowActive.count(where: { !$0 }) != pivots.count || workspace.positionActive.count(where: { !$0 }) != pivots.count {
        wrong.append("a row or a position inactive without a pivot")
    }
    #expect(wrong == [], "\(label)", sourceLocation: sourceLocation)
}

extension SparseLUTests {
    // MARK: LU-02.3

    @Test func anUpperTriangularMatrixPivotsByPositions() {
        let dense: [[Double]] = [[2, 1, 0, 3], [0, 4, 5, 0], [0, 0, 6, 7], [0, 0, 0, 8]]
        var workspace = handBuilt(dense)
        workspace.seedSingletonQueues()
        #expect(workspace.positionQueue == [0])
        // Position 0 has its one entry in row 0: the row goes to U whole, and position 1,
        // which loses row 0, is left with one active entry.
        let first = workspace.pivotPositionSingleton(0)
        #expect(first)
        #expect(workspace.positionQueue == [0, 1])
        #expect(workspace.colCount == [0, 1, 2, 2])
        #expect(workspace.rowCount == [0, 2, 2, 1])
        #expect(workspace.rowActive == [false, true, true, true])
        #expect(workspace.positionActive == [false, true, true, true])
        expectConsistent(workspace, "after one pivot")
        let second = workspace.pivotPositionSingleton(1)
        #expect(second)
        #expect(workspace.positionQueue == [0, 1, 2])
        #expect(workspace.colCount == [0, 0, 1, 2])
        // The dense matrix is the active part: zero in the pivoted rows and positions.
        #expect(workspace.denseMatrix() == [[0, 0, 0, 0], [0, 0, 0, 0], [0, 0, 6, 7], [0, 0, 0, 8]])
        expectConsistent(workspace, "after two pivots")
        let third = workspace.pivotPositionSingleton(2)
        let fourth = workspace.pivotPositionSingleton(3)
        #expect(third && fourth)
        #expect(workspace.positionQueue == [0, 1, 2, 3])
        #expect(workspace.rowQueue == [3], "a position pivot queues no row")
        // Four pivots down the diagonal; each U row is the matrix row over the positions
        // still active at its pivot (here the whole row), in the row's order.
        #expect(workspace.pivots.map(\.row) == [0, 1, 2, 3])
        #expect(workspace.pivots.map(\.position) == [0, 1, 2, 3])
        #expect(workspace.pivots.map(\.value) == [2, 4, 6, 8])
        #expect(workspace.uRows.map { $0.map(\.position) } == [[0, 1, 3], [1, 2], [2, 3], [3]])
        #expect(workspace.uRows.map { $0.map(\.value) } == [[2, 1, 3], [4, 5], [6, 7], [8]])
        // One eta per pivot, each empty (E3: a position singleton eliminates nothing).
        #expect(workspace.lEtas.map(\.pivotRow) == [0, 1, 2, 3])
        #expect(workspace.lEtas.allSatisfy { $0.rows.isEmpty && $0.multipliers.isEmpty })
        #expect(workspace.rowActive == [false, false, false, false])
        #expect(workspace.positionActive == [false, false, false, false])
        #expect(workspace.colCount == [0, 0, 0, 0] && workspace.rowCount == [0, 0, 0, 0])
        #expect(workspace.rows.allSatisfy { $0.isEmpty })
        expectConsistent(workspace, "after four pivots")
    }

    /// A position that is not a live singleton is left alone; the position's list may name
    /// rows that are no longer active, and they are passed over.
    @Test func aPositionThatIsNoSingletonIsNotPivoted() {
        var workspace = handBuilt([[3, 5], [4, 0]])
        let two = workspace.pivotPositionSingleton(0)
        #expect(!two, "position 0 holds two entries")
        workspace.positionActive[1] = false
        let inactive = workspace.pivotPositionSingleton(1)
        #expect(!inactive, "position 1 is not active")
        #expect(workspace.pivots.isEmpty && workspace.uRows.isEmpty && workspace.lEtas.isEmpty)
        #expect(workspace.rowActive == [true, true] && workspace.colCount == [2, 1])
        workspace.positionActive[1] = true
        let live = workspace.pivotPositionSingleton(1)
        #expect(live)
        #expect(workspace.positionQueue == [0])
        // Position 0 lists rows 0 and 1; row 0 is pivoted, so its one active entry is row 1's.
        #expect(workspace.positionRows[0] == [0, 1])
        let next = workspace.pivotPositionSingleton(0)
        #expect(next)
        #expect(workspace.pivots.map(\.row) == [0, 1])
        #expect(workspace.pivots.map(\.position) == [1, 0])
        #expect(workspace.pivots.map(\.value) == [5, 4])
        #expect(workspace.uRows.map { $0.map(\.value) } == [[3, 5], [4]])
        let again = workspace.pivotPositionSingleton(0)
        #expect(!again, "a pivoted position is not pivoted twice")
        expectConsistent(workspace, "after both pivots")
    }

    /// An open point of the rows (E8 (d) of the proofs: a pivot of value 0 eliminates nothing):
    /// a singleton whose one entry is a stored zero, or lies below the floor the caller
    /// gives, is not a pivot. It stays active and nothing changes.
    @Test func aPositionSingletonOfValueZeroIsNotAPivot() {
        let trials: [(value: Double, floor: Double, pivots: Bool)] = [
            (5, 0, true), (0, 0, false), (-0.0, 0, false), (.nan, 0, false), (5, 6, false), (5, 5, true), (-5, 5, true),
        ]
        for (value, floor, pivots) in trials {
            var workspace = handBuilt([[3, 5], [4, 0]])
            workspace.rows[0][1].value = value
            let took = workspace.pivotPositionSingleton(1, floor: floor)
            #expect(took == pivots, "value \(value), floor \(floor)")
            #expect(workspace.pivots.count == (pivots ? 1 : 0), "value \(value), floor \(floor): pivots")
            if pivots { continue }
            #expect(workspace.rowActive == [true, true] && workspace.positionActive == [true, true])
            #expect(workspace.rowCount == [2, 1] && workspace.colCount == [2, 1])
            #expect(workspace.rows[0].count == 2 && workspace.positionQueue == [])
            #expect(workspace.uRows.isEmpty && workspace.lEtas.isEmpty)
        }
    }
}

extension SparseLUTests {
    // MARK: LU-02.4

    @Test func aLowerTriangularMatrixPivotsByRows() {
        // The lower triangle of the proofs' E7: its etas are (1/2, 2, 7/2), (5/3, 8/3), (3/2).
        var workspace = handBuilt([[2, 0, 0, 0], [1, 3, 0, 0], [4, 5, 6, 0], [7, 8, 9, 10]])
        workspace.seedSingletonQueues()
        #expect(workspace.rowQueue == [0])
        // Row 0 has its one entry in position 0: rows 1, 2, 3 lose theirs there, and row 1 is
        // left with one entry.
        let first = workspace.pivotRowSingleton(0)
        #expect(first)
        #expect(workspace.rowQueue == [0, 1])
        #expect(workspace.rowCount == [0, 1, 2, 3])
        #expect(workspace.colCount == [0, 3, 2, 1])
        #expect(workspace.rowActive == [false, true, true, true])
        #expect(workspace.positionActive == [false, true, true, true])
        // The rows lose the entry at once; the position's list keeps naming them.
        #expect(workspace.rows.map { $0.map(\.position) } == [[], [1], [1, 2], [1, 2, 3]])
        #expect(workspace.positionRows[0] == [0, 1, 2, 3])
        #expect(workspace.denseMatrix() == [[0, 0, 0, 0], [0, 3, 0, 0], [0, 5, 6, 0], [0, 8, 9, 10]])
        expectConsistent(workspace, "after one pivot")
        let second = workspace.pivotRowSingleton(1)
        #expect(second)
        #expect(workspace.rowQueue == [0, 1, 2])
        #expect(workspace.rowCount == [0, 0, 1, 2] && workspace.colCount == [0, 0, 2, 1])
        expectConsistent(workspace, "after two pivots")
        let third = workspace.pivotRowSingleton(2)
        let fourth = workspace.pivotRowSingleton(3)
        #expect(third && fourth)
        #expect(workspace.rowQueue == [0, 1, 2, 3])
        #expect(workspace.positionQueue == [3], "a row pivot queues no position")
        // Four pivots down the diagonal; each eta holds the column below the pivot divided by
        // it (5/3 and 8/3 are not exact: compared with the same division).
        #expect(workspace.pivots.map(\.row) == [0, 1, 2, 3])
        #expect(workspace.pivots.map(\.position) == [0, 1, 2, 3])
        #expect(workspace.pivots.map(\.value) == [2, 3, 6, 10])
        #expect(workspace.lEtas.map(\.pivotRow) == [0, 1, 2, 3])
        #expect(workspace.lEtas.map(\.rows) == [[1, 2, 3], [2, 3], [3], []])
        #expect(workspace.lEtas.map(\.multipliers) == [[0.5, 2, 3.5], [5.0 / 3.0, 8.0 / 3.0], [1.5], []])
        // Each U row is the pivot alone (E4).
        #expect(workspace.uRows.map { $0.map(\.position) } == [[0], [1], [2], [3]])
        #expect(workspace.uRows.map { $0.map(\.value) } == [[2], [3], [6], [10]])
        #expect(workspace.rowActive == [false, false, false, false])
        #expect(workspace.positionActive == [false, false, false, false])
        #expect(workspace.rowCount == [0, 0, 0, 0] && workspace.colCount == [0, 0, 0, 0])
        #expect(workspace.rows.allSatisfy { $0.isEmpty })
        expectConsistent(workspace, "after four pivots")
    }

    /// A row that is not a live singleton is left alone. The list of the pivot's position may
    /// name a row that is no longer active and a row that holds no entry there: neither gets
    /// a multiplier.
    @Test func aRowThatIsNoSingletonIsNotPivoted() {
        var workspace = handBuilt([[2, 0, 0, 0], [4, 5, 0, 0], [0, 0, 7, 1], [8, 0, 0, 9]])
        workspace.positionRows[0].append(2)
        workspace.rowActive[3] = false
        workspace.colCount[0] -= 1
        workspace.colCount[3] -= 1
        let two = workspace.pivotRowSingleton(1)
        #expect(!two, "row 1 holds two entries")
        workspace.rowActive[0] = false
        let inactive = workspace.pivotRowSingleton(0)
        #expect(!inactive, "row 0 is not active")
        #expect(workspace.pivots.isEmpty && workspace.uRows.isEmpty && workspace.lEtas.isEmpty)
        workspace.rowActive[0] = true
        let live = workspace.pivotRowSingleton(0)
        #expect(live)
        #expect(workspace.lEtas.map(\.rows) == [[1]])
        #expect(workspace.lEtas.map(\.multipliers) == [[2]])
        #expect(workspace.rowQueue == [1])
        #expect(workspace.rowCount == [0, 1, 2, 2] && workspace.colCount == [0, 1, 1, 1])
        #expect(workspace.rows[2].count == 2 && workspace.rows[3].count == 2, "rows 2 and 3 are not touched")
        let again = workspace.pivotRowSingleton(0)
        #expect(!again, "a pivoted row is not pivoted twice")
        // Two rows whose one entry is in the same position: the second is left with no entry.
        // It is not a singleton and it is not queued (the matrix is singular).
        var twins = handBuilt([[2, 0], [3, 0]])
        let one = twins.pivotRowSingleton(0)
        #expect(one)
        #expect(twins.lEtas.map(\.multipliers) == [[1.5]])
        #expect(twins.rowCount == [0, 0] && twins.rowActive == [false, true] && twins.rowQueue == [])
        let other = twins.pivotRowSingleton(1)
        #expect(!other)
        expectConsistent(twins, "two rows in one position")
    }

    /// The same open point as for a position (E8 (d)): a row singleton whose entry is a stored
    /// zero, or lies below the floor the caller gives, is not a pivot, and nothing changes.
    @Test func aRowSingletonOfValueZeroIsNotAPivot() {
        let trials: [(value: Double, floor: Double, pivots: Bool)] = [
            (5, 0, true), (0, 0, false), (-0.0, 0, false), (.nan, 0, false), (5, 6, false), (5, 5, true), (-5, 5, true),
        ]
        for (value, floor, pivots) in trials {
            var workspace = handBuilt([[5, 0], [3, 4]])
            workspace.rows[0][0].value = value
            let took = workspace.pivotRowSingleton(0, floor: floor)
            #expect(took == pivots, "value \(value), floor \(floor)")
            #expect(workspace.pivots.count == (pivots ? 1 : 0), "value \(value), floor \(floor): pivots")
            if pivots {
                #expect(workspace.lEtas.map(\.multipliers) == [[3 / value]], "value \(value)")
                continue
            }
            #expect(workspace.rowActive == [true, true] && workspace.positionActive == [true, true])
            #expect(workspace.rowCount == [1, 2] && workspace.colCount == [2, 1])
            #expect(workspace.rows[1].count == 2 && workspace.rowQueue == [])
            #expect(workspace.uRows.isEmpty && workspace.lEtas.isEmpty)
        }
    }

    /// An open point of the rows: a row singleton is the pivot whatever the other entries of
    /// its position are. The threshold of the pivot search (E6: multipliers of at most 10)
    /// does not apply, so a multiplier can be large; no other entry changes (E4).
    @Test func aRowSingletonIsTakenWhateverTheSizeOfItsPosition() {
        var workspace = handBuilt([[0.0009765625, 0], [1, 1]])
        let took = workspace.pivotRowSingleton(0)
        #expect(took)
        #expect(workspace.lEtas.map(\.multipliers) == [[1024]])
        #expect(workspace.denseMatrix() == [[0, 0], [0, 1]])
        expectConsistent(workspace, "a small row singleton")
    }
}

/// A lower triangular matrix of order m with a nonzero diagonal and an entry below it with
/// probability `density`, its rows and its positions shuffled.
private func permutedTriangular(order m: Int, density: Double, seed: UInt64) -> (dense: [[Double]], nonzeros: Int) {
    var rng = SeededGenerator(seed: seed)
    let rowOf = (0..<m).shuffled(using: &rng)
    let positionOf = (0..<m).shuffled(using: &rng)
    var dense = [[Double]](repeating: [Double](repeating: 0, count: m), count: m)
    var nonzeros = 0
    for i in 0..<m {
        for p in 0...i where p == i || rng.chance(density) {
            let magnitude = rng.uniform(in: 1...9)
            dense[rowOf[i]][positionOf[p]] = rng.chance(0.5) ? magnitude : -magnitude
            nonzeros += 1
        }
    }
    return (dense, nonzeros)
}

/// E1 of the proofs read backwards: every row of B from the rows still active, the multipliers
/// and the U rows. A row is its reduced row (its U row once it is pivoted) plus, for every
/// pivot that gave it a multiplier, the multiplier times that pivot's U row.
private func recoveredRows(_ workspace: Workspace) -> [[Double]] {
    var recovered = workspace.denseMatrix()
    for (t, pivot) in workspace.pivots.enumerated() {
        let eta = workspace.lEtas[t]
        for entry in workspace.uRows[t] {
            let p = Int(entry.position)
            recovered[Int(pivot.row)][p] += entry.value
            for (k, multiplier) in zip(eta.rows, eta.multipliers) { recovered[Int(k)][p] += multiplier * entry.value }
        }
    }
    return recovered
}

/// max |a − b| over two dense matrices of the same shape.
private func largestDifference(_ a: [[Double]], _ b: [[Double]]) -> Double {
    var worst = 0.0
    for i in a.indices { worst = max(worst, maxDifference(a[i], b[i])) }
    return worst
}

/// The multipliers of the etas and the entries of the U rows: the nonzeros of L and U.
private func factorEntries(_ workspace: Workspace) -> Int {
    workspace.lEtas.reduce(0) { $0 + $1.multipliers.count } + workspace.uRows.reduce(0) { $0 + $1.count }
}

extension SparseLUTests {
    // MARK: LU-02.5

    @Test func aPermutedTriangularMatrixIsAllSingletons() {
        let m = 200
        let (dense, nonzeros) = permutedTriangular(order: m, density: 0.05, seed: 2002)
        #expect(nonzeros > 3 * m, "the triangle has entries off its diagonal")
        // As seeded: the positions go first and take the whole matrix, so no eta holds a
        // multiplier and the U rows are the rows of B.
        var workspace = handBuilt(dense)
        workspace.seedSingletonQueues()
        let taken = workspace.runSingletons()
        #expect(taken == m)
        #expect(workspace.pivots.count == m)
        #expect(!workspace.rowActive.contains(true) && !workspace.positionActive.contains(true))
        #expect(workspace.pivots.map { Int($0.row) }.sorted() == Array(0..<m))
        #expect(workspace.pivots.map { Int($0.position) }.sorted() == Array(0..<m))
        #expect(factorEntries(workspace) == nonzeros, "fill ratio 1")
        #expect(workspace.lEtas.count == m && workspace.lEtas.allSatisfy { $0.rows.isEmpty }, "position singletons alone")
        #expect(workspace.positionQueue.isEmpty && workspace.rowQueue.isEmpty)
        #expect(largestDifference(recoveredRows(workspace), dense) == 0)
        expectConsistent(workspace, "positions first")
        // The same matrix with the position queue emptied by hand: the rows take it all, each
        // U row is a pivot alone and the etas hold everything off the diagonal.
        var byRows = handBuilt(dense)
        byRows.seedSingletonQueues()
        byRows.positionQueue = []
        let takenByRows = byRows.runSingletons()
        #expect(takenByRows == m)
        #expect(byRows.uRows.count == m && byRows.uRows.allSatisfy { $0.count == 1 }, "row singletons alone")
        #expect(factorEntries(byRows) == nonzeros, "fill ratio 1")
        #expect(byRows.lEtas.reduce(0) { $0 + $1.multipliers.count } == nonzeros - m)
        #expect(largestDifference(recoveredRows(byRows), dense) <= 1e-12)
        expectConsistent(byRows, "rows alone")
    }

    @Test func theAllLogicalBasisTakesMPivots() {
        let lp = matrixLP(rows: 25, density: 0.3, seed: 1)
        let m = lp.m
        let inOrder = (0..<m).map { Int32(lp.n + $0) }
        for (label, basic) in [("all logical", inOrder), ("all logical, reversed", Array(inOrder.reversed()))] {
            var workspace = Workspace(basic: basic, lp: lp)
            workspace.seedSingletonQueues()
            let taken = workspace.runSingletons()
            #expect(taken == m, "\(label)")
            // Positions first, lower index first: pivot t is position t, in the row of its
            // logical column, with the value −1.
            #expect(workspace.pivots.map(\.position) == (0..<m).map { Int32($0) }, "\(label): positions")
            #expect(workspace.pivots.map(\.row) == basic.map { $0 - Int32(lp.n) }, "\(label): rows")
            #expect(workspace.pivots.count == m && workspace.pivots.allSatisfy { $0.value == -1 }, "\(label): values")
            #expect(workspace.lEtas.count == m && workspace.lEtas.allSatisfy { $0.rows.isEmpty }, "\(label): etas")
            #expect(workspace.uRows.count == m && workspace.uRows.allSatisfy { $0.count == 1 }, "\(label): U rows")
            #expect(!workspace.rowActive.contains(true) && !workspace.positionActive.contains(true), "\(label): flags")
            #expect(workspace.positionQueue.isEmpty && workspace.rowQueue.isEmpty, "\(label): queues")
            expectConsistent(workspace, label)
        }
    }

    /// An open point of the rows: a queue is taken in the order it was filled (the seeded
    /// part ascending, then what the pivots queued), and a position goes before any row.
    /// Position 2 is queued by the first pivot and waits behind position 3; row 3 is a
    /// singleton from the start and is still pivoted by its position, last.
    @Test func theQueuesDrainPositionsFirstInTheOrderQueued() {
        var workspace = handBuilt([[2, 0, 1, 0], [0, 3, 0, 4], [0, 5, 6, 0], [0, 7, 0, 0]])
        workspace.seedSingletonQueues()
        #expect(workspace.positionQueue == [0, 3])
        #expect(workspace.rowQueue == [3])
        let taken = workspace.runSingletons()
        #expect(taken == 4)
        #expect(workspace.pivots.map(\.position) == [0, 3, 2, 1])
        #expect(workspace.pivots.map(\.row) == [0, 1, 2, 3])
        #expect(workspace.pivots.map(\.value) == [2, 4, 6, 7])
        #expect(workspace.lEtas.count == 4 && workspace.lEtas.allSatisfy { $0.rows.isEmpty })
        #expect(workspace.uRows.map { $0.map(\.value) } == [[2, 1], [3, 4], [5, 6], [7]])
        #expect(workspace.positionQueue.isEmpty && workspace.rowQueue.isEmpty)
        expectConsistent(workspace, "after the run")
    }

    @Test func staleQueueEntriesAreSkipped() {
        var workspace = handBuilt([[2, 0, 0, 0], [1, 3, 0, 0], [4, 5, 6, 0], [7, 8, 9, 10]])
        // Queued by hand: positions and rows that hold more than one entry.
        workspace.positionQueue = [1, 0]
        workspace.rowQueue = [2, 3]
        let none = workspace.runSingletons()
        #expect(none == 0)
        #expect(workspace.pivots.isEmpty && !workspace.rowActive.contains(false) && !workspace.positionActive.contains(false))
        #expect(workspace.positionQueue.isEmpty && workspace.rowQueue.isEmpty, "both queues are empty after a run")
        // Named twice, and rows that a position pivot takes before their turn.
        workspace.positionQueue = [3, 3]
        workspace.rowQueue = [3, 0, 0]
        let taken = workspace.runSingletons()
        #expect(taken == 4)
        #expect(workspace.pivots.map(\.position) == [3, 2, 1, 0])
        #expect(workspace.pivots.map(\.row) == [3, 2, 1, 0])
        #expect(workspace.lEtas.count == 4 && workspace.lEtas.allSatisfy { $0.rows.isEmpty })
        #expect(workspace.positionQueue.isEmpty && workspace.rowQueue.isEmpty)
        expectConsistent(workspace, "after the run")
        let after = workspace.runSingletons()
        #expect(after == 0 && workspace.pivots.count == 4, "a finished workspace has nothing to take")
    }

    /// An open point of the rows (E8 (b), (d)): a singleton whose entry is below
    /// `singularityTolerance` times the largest entry of B, or a stored zero, is not a pivot.
    /// It stays active with its count, out of the queues: the pivot search meets it.
    @Test func aSingletonBelowTheToleranceIsLeftForThePivotSearch() {
        var workspace = handBuilt([[1, 0], [0, 1e-12]])
        #expect(workspace.largest == 1)
        workspace.seedSingletonQueues()
        let taken = workspace.runSingletons()
        #expect(taken == 1)
        #expect(workspace.pivots.map(\.position) == [0])
        #expect(workspace.rowActive == [false, true] && workspace.positionActive == [false, true])
        #expect(workspace.rowCount == [0, 1] && workspace.colCount == [0, 1])
        #expect(workspace.positionQueue.isEmpty && workspace.rowQueue.isEmpty)
        expectConsistent(workspace, "the tiny singleton stays active")
        // The tolerance is the judgement: an entry at it is a pivot.
        var loose = handBuilt([[1, 0], [0, 1e-12]])
        loose.seedSingletonQueues()
        let takenLoose = loose.runSingletons(singularityTolerance: 1e-12)
        #expect(takenLoose == 2)
        // A row singleton below the tolerance, in a matrix with no position singleton.
        for (tolerance, pivots) in [(1e-11, 0), (0.0, 1)] {
            var bordered = handBuilt([[1e-12, 0, 0], [1, 2, 3], [4, 5, 6]])
            bordered.seedSingletonQueues()
            #expect(bordered.rowQueue == [0] && bordered.positionQueue == [])
            let takenBordered = bordered.runSingletons(singularityTolerance: tolerance)
            #expect(takenBordered == pivots, "tolerance \(tolerance)")
            #expect(bordered.rowActive == [pivots == 0, true, true], "tolerance \(tolerance)")
            #expect(bordered.rowQueue.isEmpty, "tolerance \(tolerance)")
            expectConsistent(bordered, "tolerance \(tolerance)")
        }
        // A stored zero is no pivot whatever the tolerance.
        var zero = handBuilt([[1, 0], [0, 5]])
        zero.rows[1][0].value = 0
        zero.seedSingletonQueues()
        let takenZero = zero.runSingletons(singularityTolerance: 0)
        #expect(takenZero == 1)
        #expect(zero.rowActive == [false, true] && zero.positionActive == [false, true])
    }

    @Test func theSingletonPhaseKeepsEveryBasisOfTheFamilyConsistent() {
        var withMultipliers = 0
        var withANucleus = 0
        for (label, _, lp, basic) in mixedBasisCases() {
            let m = lp.m
            var workspace = Workspace(basic: basic, lp: lp)
            let nonzeros = workspace.rows.reduce(0) { $0 + $1.count }
            workspace.seedSingletonQueues()
            let taken = workspace.runSingletons()
            #expect(taken == workspace.pivots.count, "\(label): the pivots returned")
            let logical = basic.count(where: { Int($0) >= lp.n })
            #expect(taken >= logical, "\(label): every logical column is a position singleton")
            expectConsistent(workspace, label)
            // No fill and nothing lost: the factors and the active part hold the entries of B.
            let active = workspace.rows.reduce(0) { $0 + $1.count }
            #expect(factorEntries(workspace) + active == nonzeros, "\(label): entries")
            // No singleton is left behind.
            let leftRows = (0..<m).filter { workspace.rowActive[$0] && workspace.rowCount[$0] < 2 }
            let leftPositions = (0..<m).filter { workspace.positionActive[$0] && workspace.colCount[$0] < 2 }
            #expect(leftRows == [] && leftPositions == [], "\(label): singletons left")
            // E1: the rows of B come back from the active rows, the multipliers and U.
            let b = basisMatrix(basic, lp)
            let dense = (0..<m).map { i in (0..<m).map { b[i, $0] } }
            #expect(largestDifference(recoveredRows(workspace), dense) <= 1e-12, "\(label): the rows recovered")
            if workspace.lEtas.contains(where: { !$0.rows.isEmpty }) { withMultipliers += 1 }
            if taken < m { withANucleus += 1 }
        }
        #expect(withMultipliers > 0, "the family has row singletons with entries in their position")
        #expect(withANucleus > 0, "the family has bases the singletons do not finish")
    }
}

// MARK: - LU-02.6: a dense block stops the singleton phase

/// How the triangular part of `denseBlockBordered` is taken: by position singletons alone, by
/// row singletons alone, or by a mix of both.
private enum BorderKind: String, CaseIterable {
    case positions, rows, mixed
}

/// A matrix of order m that rows and positions can be permuted into a triangular part of order
/// k = m − 3 bordering a dense 3 × 3 block that no singleton reaches. In the unpermuted
/// numbering pivot s (s < k) is row s with position s, and step s is taken by a row singleton
/// (`rowStep[s]`) or by a position singleton:
/// - (t, s) with t < s may be an entry only when step t is a position step (row t is a U row
///   with that entry in it), (t, s) with t > s only when step s is a row step (row t loses the
///   entry with a multiplier);
/// - the border is full where those rules allow it: the rows of the position steps in the
///   three block positions, the three block rows in the positions of the row steps. So a
///   position step's row never has one entry, a row step's position never has one: each kind is
///   the only one that can take its step.
/// The block's entries are nonzero, of magnitude 1 to 9. `rowOf[s]` and `positionOf[s]` are the
/// row and the position of unpermuted index s in the matrix handed back.
private struct BorderedMatrix {
    var dense: [[Double]]
    var rowOf: [Int]
    var positionOf: [Int]
    var rowStep: [Bool]
    var nonzeros: Int
}

private func denseBlockBordered(order m: Int, kind: BorderKind, permuted: Bool, seed: UInt64) -> BorderedMatrix {
    var rng = SeededGenerator(seed: seed)
    let k = m - 3
    func entry(_ rng: inout SeededGenerator) -> Double {
        let magnitude = rng.uniform(in: 1...9)
        return rng.chance(0.5) ? magnitude : -magnitude
    }
    var rowStep = [Bool](repeating: kind == .rows, count: k)
    if kind == .mixed {
        for s in 0..<k { rowStep[s] = rng.chance(0.5) }
        // Both kinds are present whenever there is room for both.
        if k >= 2 { rowStep[0] = true; rowStep[1] = false }
    }
    var rowOf = Array(0..<m)
    var positionOf = Array(0..<m)
    if permuted {
        rowOf.shuffle(using: &rng)
        positionOf.shuffle(using: &rng)
    }
    var dense = [[Double]](repeating: [Double](repeating: 0, count: m), count: m)
    var nonzeros = 0
    func put(_ t: Int, _ s: Int, _ value: Double) {
        dense[rowOf[t]][positionOf[s]] = value
        nonzeros += 1
    }
    for s in 0..<k {
        put(s, s, entry(&rng))
        for t in 0..<k where t != s {
            let allowed = t < s ? !rowStep[t] : rowStep[s]
            if allowed && rng.chance(0.5) { put(t, s, entry(&rng)) }
        }
        for b in k..<m where rowStep[s] { put(b, s, entry(&rng)) }
        for q in k..<m where !rowStep[s] { put(s, q, entry(&rng)) }
    }
    for b in k..<m { for q in k..<m { put(b, q, entry(&rng)) } }
    return BorderedMatrix(dense: dense, rowOf: rowOf, positionOf: positionOf, rowStep: rowStep, nonzeros: nonzeros)
}

extension SparseLUTests {
    // MARK: LU-02.6

    /// A triangular matrix bordering a 3 × 3 dense block: the singletons take the triangular
    /// part and stop at the block, in the three kinds of the border, with and without a
    /// permutation of the rows and of the positions.
    @Test func aDenseBlockStopsTheSingletonPhase() {
        var matrices = 0
        for (kindIndex, kind) in BorderKind.allCases.enumerated() {
            for m in [4, 5, 12, 60] {
                for (variant, permuted) in [false, true, true].enumerated() {
                    let label = "\(kind) m=\(m) permutation \(variant)"
                    let seed = UInt64(5000 + 100 * m + 10 * variant + kindIndex)
                    let bordered = denseBlockBordered(order: m, kind: kind, permuted: permuted, seed: seed)
                    let k = m - 3
                    let dense = bordered.dense
                    let rowOf = bordered.rowOf
                    let positionOf = bordered.positionOf
                    matrices += 1
                    var workspace = handBuilt(dense)
                    #expect(workspace.rowCount.reduce(0, +) == bordered.nonzeros, "\(label): the entries of the matrix")
                    workspace.seedSingletonQueues()
                    // By construction: a border of positions starts with no row singleton, a
                    // border of rows with no position singleton.
                    if kind == .positions { #expect(workspace.rowQueue.isEmpty, "\(label): no row singleton at the start") }
                    if kind == .rows { #expect(workspace.positionQueue.isEmpty, "\(label): no position singleton at the start") }
                    let taken = workspace.runSingletons()
                    #expect(taken == m - 3, "\(label): pivots taken")
                    #expect(workspace.pivots.count == m - 3, "\(label): pivots recorded")
                    // The triangular part is pivoted, the block is what is left, each row and
                    // each position of it with its 3 entries.
                    let activeRows = (0..<m).filter { workspace.rowActive[$0] }
                    let activePositions = (0..<m).filter { workspace.positionActive[$0] }
                    #expect(activeRows == rowOf[k...].sorted(), "\(label): the rows left")
                    #expect(activePositions == positionOf[k...].sorted(), "\(label): the positions left")
                    #expect(activeRows.count == 3 && activePositions.count == 3, "\(label): 3 rows and 3 positions active")
                    #expect(activeRows.map { workspace.rowCount[$0] } == [3, 3, 3], "\(label): rowCount of the block")
                    #expect(activePositions.map { workspace.colCount[$0] } == [3, 3, 3], "\(label): colCount of the block")
                    #expect(workspace.pivots.map { Int($0.row) }.sorted() == rowOf[..<k].sorted(), "\(label): pivoted rows")
                    #expect(workspace.pivots.map { Int($0.position) }.sorted() == positionOf[..<k].sorted(), "\(label): pivoted positions")
                    #expect(workspace.positionQueue.isEmpty && workspace.rowQueue.isEmpty, "\(label): queues")
                    // The active matrix is the Schur complement of the block after the pivots,
                    // from a dense elimination of my own in the order of the construction.
                    var eliminated = dense
                    for s in 0..<k {
                        let r = rowOf[s]
                        let p = positionOf[s]
                        let pivot = eliminated[r][p]
                        if pivot == 0 { Issue.record("\(label): a zero pivot in step \(s)"); break }
                        for t in (s + 1)..<m {
                            let i = rowOf[t]
                            let multiplier = eliminated[i][p] / pivot
                            if multiplier == 0 { continue }
                            for q in 0..<m { eliminated[i][q] -= multiplier * eliminated[r][q] }
                        }
                    }
                    var schur = [[Double]](repeating: [Double](repeating: 0, count: m), count: m)
                    var block = schur
                    for i in rowOf[k...] {
                        for p in positionOf[k...] {
                            schur[i][p] = eliminated[i][p]
                            block[i][p] = dense[i][p]
                        }
                    }
                    #expect(largestDifference(workspace.denseMatrix(), schur) <= 1e-12, "\(label): the active matrix is the Schur complement")
                    #expect(largestDifference(schur, block) <= 1e-12, "\(label): the singletons leave the block as it was")
                    expectConsistent(workspace, label)
                    #expect(
                        factorEntries(workspace) + workspace.rows.reduce(0) { $0 + $1.count } == bordered.nonzeros,
                        "\(label): no entry gained or lost")
                    #expect(largestDifference(recoveredRows(workspace), dense) <= 1e-12, "\(label): the rows of the matrix recovered")
                    // Which kind of pivot did the work.
                    let withMultipliers = workspace.lEtas.filter { !$0.rows.isEmpty }.count
                    let wide = workspace.uRows.filter { $0.count > 1 }.count
                    switch kind {
                    case .positions:
                        #expect(withMultipliers == 0, "\(label): position singletons alone, no multiplier")
                        #expect(wide == k, "\(label): every U row holds its row's border")
                    case .rows:
                        #expect(withMultipliers == k, "\(label): row singletons alone, every eta holds the border rows")
                        #expect(wide == 0, "\(label): every U row is its pivot alone")
                    case .mixed:
                        #expect(withMultipliers == bordered.rowStep.count(where: { $0 }), "\(label): one eta with rows per row step")
                        #expect(wide == bordered.rowStep.count(where: { !$0 }), "\(label): one wide U row per position step")
                        if k >= 2 { #expect(withMultipliers > 0 && wide > 0, "\(label): both kinds of pivot") }
                    }
                    // A second run has nothing left to take.
                    #expect(workspace.runSingletons() == 0 && workspace.pivots.count == m - 3, "\(label): a second run")
                }
            }
        }
        #expect(matrices == 36)
    }
}

// MARK: - Group LU-03: the pivot search with a threshold (§5.2, phase 2)

/// A workspace written by hand whose position p holds `counts[p]` entries: in the rows p,
/// p + 1, … (wrapping at m), each of value 1 + its row.
private func withColumnCounts(_ counts: [Int]) -> Workspace {
    let m = counts.count
    var dense = [[Double]](repeating: [Double](repeating: 0, count: m), count: m)
    for p in 0..<m {
        for k in 0..<counts[p] { dense[(p + k) % m][p] = Double(1 + (p + k) % m) }
    }
    return handBuilt(dense)
}

extension SparseLUTests {
    // MARK: LU-03.1

    @Test func theFourSparsestPositionsAreFound() {
        // Column counts from 1 to 6 with one tie: positions 1 and 4 hold two entries each.
        let pattern = withColumnCounts([4, 2, 6, 1, 2, 3])
        #expect(pattern.colCount == [4, 2, 6, 1, 2, 3])
        #expect(pattern.sparsestPositions(limit: 4) == [3, 1, 4, 5], "by count, a tie to the lower index")
        #expect(pattern.sparsestPositions() == [3, 1, 4, 5], "the default limit is four")
        // The tie stands at the cut: positions 0 and 2 hold four entries each, one place is left.
        let cut = withColumnCounts([4, 1, 4, 2, 3, 6])
        #expect(cut.sparsestPositions(limit: 4) == [1, 3, 4, 0], "the lower index of a tie at the cut")
        // Other limits: fewer, all, more than there are, none.
        #expect(pattern.sparsestPositions(limit: 1) == [3])
        #expect(pattern.sparsestPositions(limit: 2) == [3, 1])
        #expect(pattern.sparsestPositions(limit: 6) == [3, 1, 4, 5, 0, 2])
        #expect(pattern.sparsestPositions(limit: 9) == [3, 1, 4, 5, 0, 2])
        #expect(pattern.sparsestPositions(limit: 0) == [])
        // The order of the counts along the positions decides nothing.
        #expect(withColumnCounts([6, 5, 4, 3, 2, 1]).sparsestPositions(limit: 4) == [5, 4, 3, 2])
        #expect(withColumnCounts([1, 2, 3, 4, 5, 6]).sparsestPositions(limit: 4) == [0, 1, 2, 3])
        #expect(withColumnCounts([3, 3, 3, 3, 3, 3]).sparsestPositions(limit: 4) == [0, 1, 2, 3])
        #expect(withColumnCounts([2, 5, 2, 5, 2, 5]).sparsestPositions(limit: 4) == [0, 2, 4, 1])
    }

    @Test func theSparsestPositionsAreActiveAndHoldAnEntry() {
        // A position that is no longer active is passed over; fewer than four are returned
        // when fewer are there.
        var pattern = withColumnCounts([4, 2, 6, 1, 2, 3])
        pattern.positionActive[3] = false
        #expect(pattern.sparsestPositions(limit: 4) == [1, 4, 5, 0])
        pattern.positionActive[1] = false
        pattern.positionActive[4] = false
        #expect(pattern.sparsestPositions(limit: 4) == [5, 0, 2], "three are left")
        // An active position with no entry can never be pivoted: it is not among them.
        let holes = withColumnCounts([0, 2, 3, 0, 2, 5])
        #expect(holes.positionActive[0] && holes.colCount[0] == 0)
        #expect(holes.sparsestPositions(limit: 4) == [1, 4, 2, 5])
        #expect(holes.sparsestPositions(limit: 6) == [1, 4, 2, 5])
        #expect(Workspace(m: 4).sparsestPositions(limit: 4) == [])
        #expect(Workspace(m: 0).sparsestPositions(limit: 4) == [])
        // After pivots the counts are those of the active part: the lower triangle
        // (2; 1,3; 4,5,6; 7,8,9,10) has the counts 4, 3, 2, 1.
        var triangle = handBuilt([[2, 0, 0, 0], [1, 3, 0, 0], [4, 5, 6, 0], [7, 8, 9, 10]])
        #expect(triangle.sparsestPositions(limit: 4) == [3, 2, 1, 0])
        let rowTaken = triangle.pivotRowSingleton(0)
        #expect(rowTaken)
        #expect(triangle.sparsestPositions(limit: 4) == [3, 2, 1], "position 0 is pivoted")
        let positionTaken = triangle.pivotPositionSingleton(3)
        #expect(positionTaken)
        #expect(triangle.colCount == [0, 2, 1, 0])
        #expect(triangle.sparsestPositions(limit: 4) == [2, 1], "row 3 took its entries with it")
    }
}

/// `columnMax` of every position, in order.
private func columnMaxima(_ workspace: Workspace) -> [Double] {
    (0..<workspace.m).map { workspace.columnMax(Int32($0)) }
}

extension SparseLUTests {
    // MARK: LU-03.2

    @Test func columnMaxIgnoresInactiveRowsAndDroppedEntries() {
        var example = handBuilt([[9, 1, 0, 2], [-3, 4, 0, 0], [5, -8, 7, 0], [0, 2, -6, 1]])
        #expect(columnMaxima(example) == [9, 8, 7, 2], "everything active: the largest magnitudes")
        // Row 0 is deactivated by its flag alone: its entries still stand in `rows[0]`.
        example.rowActive[0] = false
        #expect(example.rows[0].count == 3)
        #expect(columnMaxima(example) == [5, 8, 7, 1], "without row 0")
        // Row 2 loses its entry in position 1 as a pivot or a drop takes one: from the row
        // and from both counts. The list of position 1 still names row 2.
        example.rows[2].remove(at: 1)
        example.rowCount[2] -= 1
        example.colCount[1] -= 1
        #expect(example.positionRows[1] == [0, 1, 2, 3])
        #expect(example.columnMax(1) == 4, "the dropped −8 and the 1 of the inactive row are passed over")
        #expect(columnMaxima(example) == [5, 4, 7, 1])
        // A position that is no longer active has no active entry.
        example.positionActive[2] = false
        #expect(example.columnMax(2) == 0)
        // A position whose rows are all inactive.
        example.rowActive[3] = false
        #expect(example.columnMax(3) == 0)
        #expect(columnMaxima(example) == [5, 4, 0, 0])
    }

    @Test func anEntryIsReadOnlyWhereItsRowAndItsPositionAreActive() {
        var example = handBuilt([[9, 1, 0, 2], [-3, 4, 0, 0], [5, -8, 7, 0], [0, 2, -6, 1]])
        #expect(example.entry(row: 1, position: 0) == -3)
        #expect(example.entry(row: 2, position: 2) == 7)
        #expect(example.entry(row: 0, position: 3) == 2)
        #expect(example.entry(row: 1, position: 2) == nil, "row 1 has no entry in position 2")
        example.rowActive[0] = false
        #expect(example.entry(row: 0, position: 0) == nil, "an inactive row, though its list holds the entry")
        #expect(example.entry(row: 1, position: 0) == -3)
        example.rows[2].remove(at: 1)
        example.rowCount[2] -= 1
        example.colCount[1] -= 1
        #expect(example.entry(row: 2, position: 1) == nil, "a dropped entry, though the position's list names the row")
        #expect(example.entry(row: 2, position: 0) == 5)
        #expect(example.entry(row: 2, position: 2) == 7)
        example.positionActive[2] = false
        #expect(example.entry(row: 2, position: 2) == nil, "an inactive position")
        #expect(example.entry(row: 3, position: 2) == nil, "an inactive position")
        #expect(example.entry(row: 3, position: 3) == 1)
    }

    @Test func columnMaxPassesOverANaNAndFollowsThePivots() {
        // A NaN hides nothing and is not the largest; the entry itself is read as it is.
        var odd = handBuilt([[1, 2], [3, 4]])
        odd.rows[0][0].value = .nan
        #expect(odd.columnMax(0) == 3, "a NaN beside a 3")
        #expect(odd.entry(row: 0, position: 0)?.isNaN == true)
        odd.rows[1][0].value = .nan
        #expect(odd.columnMax(0) == 0, "nothing but NaN")
        // A stored zero is an entry of value 0.
        odd.rows[0][1].value = 0
        #expect(odd.entry(row: 0, position: 1) == 0)
        #expect(odd.columnMax(1) == 4)
        odd.rows[1][1].value = 0
        #expect(odd.columnMax(1) == 0, "nothing but stored zeros")
        // Magnitudes, not values.
        let signed = handBuilt([[1, -5], [-7, 2]])
        #expect(columnMaxima(signed) == [7, 5])
        #expect(columnMaxima(Workspace(m: 3)) == [0, 0, 0], "no entry at all")
        // After the pivots of LU-02 on the lower triangle (2; 1,3; 4,5,6; 7,8,9,10).
        var triangle = handBuilt([[2, 0, 0, 0], [1, 3, 0, 0], [4, 5, 6, 0], [7, 8, 9, 10]])
        #expect(columnMaxima(triangle) == [7, 8, 9, 10])
        let rowTaken = triangle.pivotRowSingleton(0)
        #expect(rowTaken)
        #expect(columnMaxima(triangle) == [0, 8, 9, 10])
        #expect(triangle.positionRows[0] == [0, 1, 2, 3], "the list of position 0 is kept lazily")
        #expect(triangle.entry(row: 0, position: 0) == nil, "the pivot's own entry")
        #expect(triangle.entry(row: 1, position: 0) == nil, "lost to the pivot at once")
        #expect(triangle.entry(row: 1, position: 1) == 3)
        let positionTaken = triangle.pivotPositionSingleton(3)
        #expect(positionTaken)
        #expect(columnMaxima(triangle) == [0, 5, 6, 0], "row 3 moved to U")
        #expect(triangle.entry(row: 3, position: 1) == nil)
        #expect(triangle.entry(row: 2, position: 1) == 5)
    }

    @Test func columnMaxAndEntryAgreeWithTheActiveMatrixOnTheFamily() {
        var seen = 0
        for (label, _, lp, basic) in mixedBasisCases() {
            var workspace = Workspace(basic: basic, lp: lp)
            for stage in ["at the build", "after the singletons"] {
                let dense = workspace.denseMatrix()
                let m = workspace.m
                var wrongMax: [Int] = []
                var wrongEntry: [String] = []
                for p in 0..<m {
                    var expected = 0.0
                    for i in 0..<m {
                        expected = max(expected, dense[i][p].magnitude)
                        let read = workspace.entry(row: Int32(i), position: Int32(p))
                        if dense[i][p] == 0 ? read != nil : read != dense[i][p] { wrongEntry.append("(\(i), \(p))") }
                    }
                    if workspace.columnMax(Int32(p)) != expected { wrongMax.append(p) }
                    if expected > 0 { seen += 1 }
                }
                #expect(wrongMax == [], "\(label), \(stage): positions whose columnMax differs")
                #expect(wrongEntry == [], "\(label), \(stage): entries read wrongly")
                workspace.seedSingletonQueues()
                _ = workspace.runSingletons()
            }
        }
        #expect(seen > 0)
    }
}

/// A chosen pivot as text, "(row, position)" or "nil": a tuple has no `==`.
private func pivotText(_ pivot: (row: Int32, position: Int32)?) -> String {
    guard let pivot else { return "nil" }
    return "(\(pivot.row), \(pivot.position))"
}

/// The 6 × 6 pattern of LU-03.3: the entry of row 0 in position 0 has the smallest Markowitz
/// count, (2 − 1)·(2 − 1) = 1, and stands beside a 10; the next count, 2, is that of the 3
/// in (row 0, position 1). Counts by position: 2, 3, 4, 3, 4, 4; by row: 2, 4, 3, 4, 4, 3.
private func thresholdPattern(corner: Double) -> [[Double]] {
    [
        [corner, 3, 0, 0, 0, 0],
        [10, 0, 2, 4, 0, 1],
        [0, 5, 6, 0, 1, 0],
        [0, 0, 7, 3, 2, 8],
        [0, 2, 0, 5, 4, 6],
        [0, 0, 3, 0, 9, 2],
    ]
}

extension SparseLUTests {
    // MARK: LU-03.3

    @Test func theSmallestMarkowitzCountWins() {
        // Counts by position 2, 3, 2, 4 and by row 3, 3, 2, 3. Every entry passes the
        // threshold; the counts (rowCount − 1)·(colCount − 1) are
        //   2 4 . 6
        //   2 4 . 6
        //   . . 1 3
        //   . 4 2 6
        // so the 4 of (row 2, position 2) wins: it is not in the first position looked at
        // (position 0) and it is not the largest of its position (the 8 is).
        let example = handBuilt([[6, 2, 0, 5], [5, 1, 0, 7], [0, 0, 4, 3], [0, 9, 8, 1]])
        #expect(example.rowCount == [3, 3, 2, 3])
        #expect(example.colCount == [2, 3, 2, 4])
        #expect(example.sparsestPositions() == [0, 2, 1, 3])
        #expect(pivotText(example.choosePivot(pivotThreshold: 0.1, singularityTolerance: 1e-11)) == "(2, 2)")
        #expect(pivotText(example.choosePivot(singularityTolerance: 1e-11)) == "(2, 2)", "the default threshold is a tenth")
        #expect(NumericsConstants.sparseLUPivotThreshold == 0.1)
    }

    @Test func anEntryBelowATenthOfItsColumnIsNeverChosen() {
        // The sparsest candidate is 0.09 of its position's largest entry: not chosen.
        let below = handBuilt(thresholdPattern(corner: 0.9))
        #expect(below.rowCount == [2, 4, 3, 4, 4, 3])
        #expect(below.colCount == [2, 3, 4, 3, 4, 4])
        #expect(below.sparsestPositions() == [0, 1, 3, 2])
        #expect(pivotText(below.choosePivot(singularityTolerance: 1e-11)) == "(0, 1)", "0.9 beside 10")
        // At a tenth exactly the entry is a candidate (0.1 · 10 is 1 in doubles), and wins.
        #expect(0.1 * 10.0 == 1.0)
        let at = handBuilt(thresholdPattern(corner: 1))
        #expect(pivotText(at.choosePivot(singularityTolerance: 1e-11)) == "(0, 0)", "1 beside 10")
        // The threshold is the argument: at 0.05 the 0.9 is a candidate; at 1 only the
        // largest entry of each position is, and the 10 has the smallest count of those.
        #expect(pivotText(below.choosePivot(pivotThreshold: 0.05, singularityTolerance: 1e-11)) == "(0, 0)")
        #expect(pivotText(below.choosePivot(pivotThreshold: 1, singularityTolerance: 1e-11)) == "(1, 0)")
    }

    @Test func aStoredZeroOrANaNIsNeverChosen() {
        // With the threshold 0 every entry passes it: a stored zero and a NaN still are no
        // pivot, though the corner has the smallest count.
        for corner in [0.0, Double.nan] {
            var odd = handBuilt(thresholdPattern(corner: 1))
            odd.rows[0][0].value = corner
            #expect(odd.colCount[0] == 2 && odd.rowCount[0] == 2)
            #expect(pivotText(odd.choosePivot(pivotThreshold: 0, singularityTolerance: 1e-11)) == "(0, 1)", "corner \(corner), threshold 0")
            #expect(pivotText(odd.choosePivot(singularityTolerance: 1e-11)) == "(0, 1)", "corner \(corner)")
        }
        // A position whose entries are all stored zeros: its largest is 0, and 0 ≥ 0.1 · 0.
        var zeros = handBuilt(thresholdPattern(corner: 1))
        zeros.rows[0][0].value = 0
        zeros.rows[1][0].value = 0
        #expect(zeros.columnMax(0) == 0 && zeros.colCount[0] == 2)
        #expect(pivotText(zeros.choosePivot(singularityTolerance: 1e-11)) == "(0, 1)", "a position of zeros")
    }

    @Test func theChosenPivotOfEveryNucleusOfTheFamilyHasTheSmallestCount() {
        var nuclei = 0
        for (label, _, lp, basic) in mixedBasisCases() {
            var workspace = Workspace(basic: basic, lp: lp)
            workspace.seedSingletonQueues()
            _ = workspace.runSingletons()
            let chosen = workspace.choosePivot(singularityTolerance: 1e-11)
            guard workspace.rowActive.contains(true) else {
                #expect(chosen == nil, "\(label): a pivot with nothing active")
                continue
            }
            nuclei += 1
            // The active matrix and its counts, from the dense rows alone.
            let dense = workspace.denseMatrix()
            let m = workspace.m
            var rowCounts = [Int](repeating: 0, count: m)
            var colCounts = [Int](repeating: 0, count: m)
            var colMax = [Double](repeating: 0, count: m)
            for i in 0..<m {
                for p in 0..<m where dense[i][p] != 0 {
                    rowCounts[i] += 1
                    colCounts[p] += 1
                    colMax[p] = max(colMax[p], dense[i][p].magnitude)
                }
            }
            var order: [Int] = []
            for p in 0..<m where colCounts[p] > 0 { order.append(p) }
            order.sort { colCounts[$0] != colCounts[$1] ? colCounts[$0] < colCounts[$1] : $0 < $1 }
            let four = Array(order.prefix(4))
            var smallest = Int.max
            for p in four {
                for i in 0..<m where dense[i][p] != 0 && dense[i][p].magnitude >= 0.1 * colMax[p] {
                    smallest = min(smallest, (rowCounts[i] - 1) * (colCounts[p] - 1))
                }
            }
            guard let chosen else {
                Issue.record("\(label): no pivot in a nucleus of \(order.count) positions")
                continue
            }
            let i = Int(chosen.row)
            let p = Int(chosen.position)
            #expect(four.contains(p), "\(label): position \(p) is not among the four sparsest \(four)")
            #expect(dense[i][p] != 0 && dense[i][p].magnitude >= 0.1 * colMax[p], "\(label): (\(i), \(p)) is below the threshold")
            #expect((rowCounts[i] - 1) * (colCounts[p] - 1) == smallest, "\(label): the count of (\(i), \(p))")
        }
        #expect(nuclei > 0, "no basis of the family leaves a nucleus")
    }
}

/// The first 6 × 6 pattern of LU-03.4. Counts by row 2, 3, 3, 4, 3, 3 and by position
/// 2, 3, 4, 2, 4, 3. Row 0 holds two entries, both with the Markowitz count 1, the smallest:
/// the 2 in position 0 and `far` in position 3. Every other candidate has a count of 2 or more.
private func magnitudeTiePattern(far: Double) -> [[Double]] {
    [
        [2, 0, 0, far, 0, 0],
        [3, 4, 1, 0, 0, 0],
        [0, 5, 6, 0, 1, 0],
        [0, 0, 7, 3, 2, 8],
        [0, 2, 0, 0, 4, 6],
        [0, 0, 3, 0, 9, 2],
    ]
}

/// The second 6 × 6 pattern of LU-03.4. Counts by row 3, 2, 3, 4, 2, 4 and by position
/// 2, 3, 4, 2, 4, 3. Two entries have the Markowitz count 1, the smallest, and the same
/// magnitude: the 5 of (row 4, position 0), in the position looked at first, and the −5 of
/// (row 1, position 3).
private func rowTiePattern() -> [[Double]] {
    [
        [0, 3, 4, 0, 1, 0],
        [0, 0, 0, -5, 0, 2],
        [1, 5, 6, 0, 0, 0],
        [0, 0, 7, 2, 2, 8],
        [5, 0, 0, 0, 4, 0],
        [0, 2, 3, 0, 9, 2],
    ]
}

/// `rowTiePattern()` with its rows 1 and 4 exchanged and the −5 made a −6: the two entries of
/// count 1 are the 5 of (row 1, position 0) and the −6 of (row 4, position 3): the larger
/// one is in the higher row and in the position looked at later.
private func magnitudeBeforeRowPattern() -> [[Double]] {
    [
        [0, 3, 4, 0, 1, 0],
        [5, 0, 0, 0, 4, 0],
        [1, 5, 6, 0, 0, 0],
        [0, 0, 7, 2, 2, 8],
        [0, 0, 0, -6, 0, 2],
        [0, 2, 3, 0, 9, 2],
    ]
}

extension SparseLUTests {
    // MARK: LU-03.4

    @Test func tiesGoToTheLargerMagnitudeThenTheLowerRow() {
        // Rule 1, the larger magnitude: |−7| against 2, both of count 1.
        let byMagnitude = handBuilt(magnitudeTiePattern(far: -7))
        #expect(byMagnitude.rowCount == [2, 3, 3, 4, 3, 3])
        #expect(byMagnitude.colCount == [2, 3, 4, 2, 4, 3])
        #expect(byMagnitude.sparsestPositions() == [0, 3, 1, 5])
        #expect(pivotText(byMagnitude.choosePivot(singularityTolerance: 1e-11)) == "(0, 3)", "the −7, not the 2 seen first")
        // The dense 3 × 3 of E7: every count is 4 and every entry passes; the 9 is the largest.
        let dense = handBuilt([[2, 1, 1], [4, 3, 3], [8, 7, 9]])
        #expect(pivotText(dense.choosePivot(singularityTolerance: 1e-11)) == "(2, 2)", "the largest of nine equal counts")
        // Rule 2, the lower row: 5 in row 4 against −5 in row 1, both of count 1.
        let byRow = handBuilt(rowTiePattern())
        #expect(byRow.rowCount == [3, 2, 3, 4, 2, 4])
        #expect(byRow.colCount == [2, 3, 4, 2, 4, 3])
        #expect(byRow.sparsestPositions() == [0, 3, 1, 5])
        #expect(pivotText(byRow.choosePivot(singularityTolerance: 1e-11)) == "(1, 3)", "row 1, not row 4 seen first")
        // Four equal counts, the two 2s the largest: the one in row 0.
        let small = handBuilt([[1, 2], [2, 1]])
        #expect(pivotText(small.choosePivot(singularityTolerance: 1e-11)) == "(0, 1)", "the 2 of row 0")
    }

    @Test func theLargerMagnitudeGoesBeforeTheLowerRow() {
        let example = handBuilt(magnitudeBeforeRowPattern())
        #expect(example.rowCount == [3, 2, 3, 4, 2, 4])
        #expect(example.colCount == [2, 3, 4, 2, 4, 3])
        #expect(example.sparsestPositions() == [0, 3, 1, 5])
        #expect(pivotText(example.choosePivot(singularityTolerance: 1e-11)) == "(4, 3)", "the −6 of row 4, not the 5 of row 1")
    }

    @Test func aTieInOneRowGoesToTheLowerPosition() {
        // Same count, same magnitude, same row: the 2 of position 0 and the −2 (or 2) of
        // position 3. The lower position decides.
        for far in [-2.0, 2.0] {
            let example = handBuilt(magnitudeTiePattern(far: far))
            #expect(example.sparsestPositions() == [0, 3, 1, 5])
            #expect(pivotText(example.choosePivot(singularityTolerance: 1e-11)) == "(0, 0)", "far \(far)")
        }
        let ones = handBuilt([[1, 1], [1, 1]])
        #expect(pivotText(ones.choosePivot(singularityTolerance: 1e-11)) == "(0, 0)", "four equal entries")
    }
}

/// The 6 × 6 pattern of LU-03.5: the four sparsest positions (0 to 3, two entries each) hold
/// entries of 1e-13 to 3e-13 beside a largest entry of 8, and positions 4 and 5 are full.
/// Counts by row 4, 4, 4, 4, 2, 2 and by position 2, 2, 2, 2, 6, 6.
private func unusablePattern() -> [[Double]] {
    [
        [1e-13, 0, 0, 2e-13, 3, 1],
        [2e-13, 1e-13, 0, 0, 5, 2],
        [0, 3e-13, 1e-13, 0, 1, 4],
        [0, 0, 2e-13, 1e-13, 2, 8],
        [0, 0, 0, 0, 4, 6],
        [0, 0, 0, 0, 2, 7],
    ]
}

/// A copy with the entries of every row and the rows of every position's list in another
/// order: the matrix is the same.
private func shuffled(_ workspace: Workspace, seed: UInt64) -> Workspace {
    var rng = SeededGenerator(seed: seed)
    var copy = workspace
    for i in 0..<copy.m { copy.rows[i].shuffle(using: &rng) }
    for p in 0..<copy.m { copy.positionRows[p].shuffle(using: &rng) }
    return copy
}

/// The positions of every row's entries, in the order the row holds them.
private func rowOrders(_ workspace: Workspace) -> [[Int32]] {
    workspace.rows.map { row in row.map { $0.position } }
}

/// The pivot §5.2 defines, computed from the dense active matrix alone, as `pivotText`
/// writes one: among the four positions with the fewest entries (ties to the lower index)
/// of those whose largest magnitude is not below `tolerance · largest`, the entries of at
/// least `threshold` times their position's largest and not below the tolerance either;
/// the smallest Markowitz count, then the larger magnitude, the lower row, the lower position.
private func referencePivot(_ workspace: Workspace, threshold: Double, tolerance: Double) -> String {
    let dense = workspace.denseMatrix()
    let m = workspace.m
    let floor = tolerance * workspace.largest
    var rowCounts = [Int](repeating: 0, count: m)
    var colCounts = [Int](repeating: 0, count: m)
    var colMax = [Double](repeating: 0, count: m)
    for i in 0..<m {
        for p in 0..<m where dense[i][p] != 0 {
            rowCounts[i] += 1
            colCounts[p] += 1
            colMax[p] = max(colMax[p], dense[i][p].magnitude)
        }
    }
    var usable: [Int] = []
    for p in 0..<m where colMax[p] > 0 && colMax[p] >= floor { usable.append(p) }
    usable.sort { colCounts[$0] != colCounts[$1] ? colCounts[$0] < colCounts[$1] : $0 < $1 }
    var best: (count: Int, magnitude: Double, row: Int, position: Int)?
    for p in usable.prefix(4) {
        for i in 0..<m {
            let magnitude = dense[i][p].magnitude
            guard magnitude > 0, magnitude >= floor, magnitude >= threshold * colMax[p] else { continue }
            let count = (rowCounts[i] - 1) * (colCounts[p] - 1)
            if let held = best {
                var better = p < held.position
                if count != held.count {
                    better = count < held.count
                } else if magnitude != held.magnitude {
                    better = magnitude > held.magnitude
                } else if i != held.row {
                    better = i < held.row
                }
                if !better { continue }
            }
            best = (count, magnitude, i, p)
        }
    }
    guard let best else { return "nil" }
    return "(\(best.row), \(best.position))"
}

extension SparseLUTests {
    // MARK: LU-03.5

    @Test func noUsablePositionGivesNil() {
        // After the pivot on the 1, what is left is below 1e-11 times the largest entry of B.
        var block = handBuilt([[1, 0, 0], [0, 1e-12, 2e-12], [0, 3e-12, 4e-12]])
        block.seedSingletonQueues()
        let taken = block.runSingletons()
        #expect(taken == 1)
        #expect(block.rowActive == [false, true, true])
        #expect(block.colCount == [0, 2, 2])
        #expect(block.largest == 1, "the largest entry of B, not of what is left")
        #expect(pivotText(block.choosePivot(singularityTolerance: 1e-11)) == "nil", "nothing usable is left")
        #expect(block.sparsestPositions() == [1, 2])
        #expect(block.sparsestPositions(floor: 1e-11) == [])
        // With a smaller tolerance the same block has a pivot: four counts of 1, the largest entry.
        #expect(pivotText(block.choosePivot(singularityTolerance: 1e-13)) == "(2, 2)")
        #expect(pivotText(block.choosePivot(singularityTolerance: 0)) == "(2, 2)")
        // "Below" is strict: at 4e-12 position 2 is usable by its 4e-12, position 1 is not.
        #expect(block.sparsestPositions(floor: 4e-12) == [2])
        #expect(pivotText(block.choosePivot(singularityTolerance: 4e-12)) == "(2, 2)")
        #expect(pivotText(block.choosePivot(singularityTolerance: 5e-12)) == "nil")
        // Nothing active, or no entry at all.
        #expect(pivotText(Workspace(m: 0).choosePivot(singularityTolerance: 1e-11)) == "nil")
        #expect(pivotText(Workspace(m: 3).choosePivot(singularityTolerance: 1e-11)) == "nil")
        var triangle = handBuilt([[2, 0, 0, 0], [1, 3, 0, 0], [4, 5, 6, 0], [7, 8, 9, 10]])
        triangle.seedSingletonQueues()
        let all = triangle.runSingletons()
        #expect(all == 4)
        #expect(pivotText(triangle.choosePivot(singularityTolerance: 1e-11)) == "nil", "everything is pivoted")
        // Entries that are all stored zeros are no pivot at any tolerance.
        var zeros = handBuilt([[1, 2], [3, 4]])
        for i in 0..<2 {
            for slot in 0..<2 { zeros.rows[i][slot].value = 0 }
        }
        #expect(pivotText(zeros.choosePivot(singularityTolerance: 0)) == "nil")
        #expect(zeros.sparsestPositions() == [0, 1])
        #expect(zeros.sparsestPositions(floor: 0) == [])
    }

    @Test func theFourSparsestAreChosenAmongTheUsablePositions() {
        // The four sparsest positions are all below the tolerance and a fifth is usable:
        // `nil` would be a false "singular". The search goes on to positions 4 and 5.
        let example = handBuilt(unusablePattern())
        #expect(example.largest == 8)
        #expect(example.rowCount == [4, 4, 4, 4, 2, 2])
        #expect(example.colCount == [2, 2, 2, 2, 6, 6])
        #expect(example.sparsestPositions() == [0, 1, 2, 3])
        #expect(example.sparsestPositions(floor: 8e-11) == [4, 5])
        #expect(example.sparsestPositions(limit: 1, floor: 8e-11) == [4])
        // Four candidates of count 5 (rows 4 and 5 in positions 4 and 5): the 7 is the largest.
        #expect(pivotText(example.choosePivot(singularityTolerance: 1e-11)) == "(5, 5)")
        // With the tolerance 0 the four sparsest are usable: eight counts of 3, the 3e-13.
        #expect(pivotText(example.choosePivot(singularityTolerance: 0)) == "(2, 1)")
        // A floor of 0 leaves out a position of stored zeros; no floor does not look.
        var zeros = handBuilt(thresholdPattern(corner: 1))
        zeros.rows[0][0].value = 0
        zeros.rows[1][0].value = 0
        #expect(zeros.sparsestPositions() == [0, 1, 3, 2])
        #expect(zeros.sparsestPositions(floor: 0) == [1, 3, 2, 4])
    }

    @Test func anEntryBelowTheToleranceIsNotChosenInAUsablePosition() {
        // Position 0 is usable by its 2e-11 (the largest entry of B is 1). Its 5e-12 passes
        // the threshold (a quarter of 2e-11) and has the smallest count, 1, but is below
        // the tolerance: it is no pivot here, as it is none for the singleton phase. Of the
        // two candidates of count 3, the 2e-11 of (1, 0) and the 0.5 of (0, 2), the larger wins.
        let example = handBuilt([
            [5e-12, 0, 0.5, 0],
            [2e-11, 1, 0.5, 0.5],
            [0, 0.5, 0.25, 1],
            [0, 0.25, 1, 0.5],
        ])
        #expect(example.largest == 1)
        #expect(example.rowCount == [2, 4, 3, 3])
        #expect(example.colCount == [2, 3, 4, 3])
        #expect(example.sparsestPositions(floor: 1e-11) == [0, 1, 3, 2])
        #expect(pivotText(example.choosePivot(singularityTolerance: 1e-11)) == "(0, 2)")
        // At or under the entry's own magnitude it is the pivot ("below" is strict).
        #expect(pivotText(example.choosePivot(singularityTolerance: 5e-12)) == "(0, 0)")
        #expect(pivotText(example.choosePivot(singularityTolerance: 1e-12)) == "(0, 0)")
    }

    @Test func theChoiceDoesNotDependOnInsertionOrder() {
        let patterns: [(label: String, dense: [[Double]], expected: String)] = [
            ("the threshold pattern, corner 0.9", thresholdPattern(corner: 0.9), "(0, 1)"),
            ("the threshold pattern, corner 1", thresholdPattern(corner: 1), "(0, 0)"),
            ("the magnitude tie", magnitudeTiePattern(far: -7), "(0, 3)"),
            ("the position tie", magnitudeTiePattern(far: -2), "(0, 0)"),
            ("the row tie", rowTiePattern(), "(1, 3)"),
            ("magnitude before row", magnitudeBeforeRowPattern(), "(4, 3)"),
            ("the unusable pattern", unusablePattern(), "(5, 5)"),
        ]
        var reordered = 0
        for (label, dense, expected) in patterns {
            let built = handBuilt(dense)
            #expect(pivotText(built.choosePivot(singularityTolerance: 1e-11)) == expected, "\(label): as built")
            let positions = built.sparsestPositions(floor: 1e-11 * built.largest)
            let maxima = columnMaxima(built)
            var different: [String] = []
            for shuffle in 0..<20 {
                let mixed = shuffled(built, seed: UInt64(1000 + shuffle))
                if rowOrders(mixed) != rowOrders(built) { reordered += 1 }
                let chosen = pivotText(mixed.choosePivot(singularityTolerance: 1e-11))
                if chosen != expected { different.append("shuffle \(shuffle): \(chosen)") }
                if mixed.sparsestPositions(floor: 1e-11 * mixed.largest) != positions || columnMaxima(mixed) != maxima {
                    different.append("shuffle \(shuffle): the positions or their largest entries")
                }
            }
            #expect(different == [], "\(label)")
        }
        #expect(reordered > 0, "no shuffle changed the order of a row")
    }

    @Test func theChoiceOnEveryNucleusOfTheFamilyIsTheOneTheRulesDefine() {
        var nuclei = 0
        var refused = 0
        for (label, _, lp, basic) in mixedBasisCases() {
            var workspace = Workspace(basic: basic, lp: lp)
            workspace.seedSingletonQueues()
            _ = workspace.runSingletons()
            guard workspace.rowActive.contains(true) else { continue }
            nuclei += 1
            let mixed = shuffled(workspace, seed: UInt64(nuclei))
            var different: [String] = []
            for tolerance in [1e-11, 0.01, 0.5, 2] {
                for threshold in [0.1, 0.5, 1] {
                    let expected = referencePivot(workspace, threshold: threshold, tolerance: tolerance)
                    let chosen = pivotText(workspace.choosePivot(pivotThreshold: threshold, singularityTolerance: tolerance))
                    let again = pivotText(mixed.choosePivot(pivotThreshold: threshold, singularityTolerance: tolerance))
                    if chosen != expected || again != expected {
                        different.append("tolerance \(tolerance), threshold \(threshold): \(chosen) and \(again) for \(expected)")
                    }
                    if expected == "nil" { refused += 1 }
                }
            }
            #expect(different == [], "\(label)")
        }
        #expect(nuclei > 0, "no basis of the family leaves a nucleus")
        #expect(refused > 0, "no tolerance of the test refuses a whole nucleus")
    }
}

// MARK: - Group LU-04: elimination and fill (§5.2, "Elimination")

extension SparseLUTests {
    // MARK: LU-04.1

    /// The row's test, on every basis of the family and every row of it: the loaded row is
    /// the row of the dense matrix, with a mark exactly where the row holds an entry and the
    /// positions listed in the row's order; clearing leaves both arrays zero and false.
    @Test func theScatterRoundTrips() {
        var loadedEntries = 0
        for (label, _, lp, basic) in mixedBasisCases() {
            var workspace = Workspace(basic: basic, lp: lp)
            let m = lp.m
            let dense = workspace.denseMatrix()
            let zeros = [Double](repeating: 0, count: m)
            let unmarked = [Bool](repeating: false, count: m)
            #expect(workspace.scatter == zeros && workspace.scatterMark == unmarked, "\(label): before any load")
            var wrongLoads: [Int] = []
            var wrongClears: [Int] = []
            for i in 0..<m {
                workspace.loadPivotRow(Int32(i))
                let marks = dense[i].map { $0 != 0 }
                let listed = workspace.rows[i].map(\.position)
                if workspace.scatter != dense[i] || workspace.scatterMark != marks || workspace.scatterLoaded != listed {
                    wrongLoads.append(i)
                }
                loadedEntries += workspace.scatterLoaded.count
                workspace.clearPivotRow()
                if workspace.scatter != zeros || workspace.scatterMark != unmarked || !workspace.scatterLoaded.isEmpty {
                    wrongClears.append(i)
                }
            }
            #expect(wrongLoads == [], "\(label): rows whose load is not the row")
            #expect(wrongClears == [], "\(label): rows whose clearing leaves something")
        }
        #expect(loadedEntries > 1000, "the family loads entries")
    }

    /// Both arrays are sized m once, at the build; a load replaces what was loaded (the
    /// arrays hold one row), a row with no entry loads nothing, a clear with nothing loaded
    /// changes nothing, and neither changes anything else of the workspace.
    @Test func theScatterIsSizedOnceAndHoldsOneRow() {
        for m in [0, 1, 5] {
            var fresh = Workspace(m: m)
            #expect(fresh.scatter == [Double](repeating: 0, count: m), "m = \(m)")
            #expect(fresh.scatterMark == [Bool](repeating: false, count: m), "m = \(m)")
            #expect(fresh.scatter.count == m && fresh.scatterMark.count == m && fresh.scatterLoaded == [], "m = \(m)")
            fresh.clearPivotRow()
            #expect(fresh.scatter.count == m && fresh.scatterMark.count == m, "m = \(m): after a clear with nothing loaded")
        }
        let dense: [[Double]] = [[0, 3, 0, -2], [1, 0, 0, 0], [0, 0, 0, 0], [5, 6, 7, 8]]
        var example = handBuilt(dense)
        example.loadPivotRow(0)
        #expect(example.scatter == [0, 3, 0, -2])
        #expect(example.scatterMark == [false, true, false, true])
        #expect(example.scatterLoaded == [1, 3])
        example.loadPivotRow(1)
        #expect(example.scatter == [1, 0, 0, 0], "a load replaces what was loaded")
        #expect(example.scatterMark == [true, false, false, false])
        #expect(example.scatterLoaded == [0])
        example.loadPivotRow(2)
        #expect(example.scatter == [0, 0, 0, 0], "a row with no entry loads nothing")
        #expect(example.scatterMark == [false, false, false, false])
        #expect(example.scatterLoaded == [])
        example.loadPivotRow(3)
        #expect(example.scatter == [5, 6, 7, 8])
        #expect(example.scatterMark == [true, true, true, true])
        #expect(example.scatterLoaded == [0, 1, 2, 3])
        example.clearPivotRow()
        example.clearPivotRow()
        #expect(example.scatter == [0, 0, 0, 0], "cleared, and cleared again")
        #expect(example.scatterMark == [false, false, false, false])
        #expect(example.scatterLoaded == [])
        #expect(example.scatter.count == 4 && example.scatterMark.count == 4)
        #expect(example.denseMatrix() == dense, "the rows are not touched")
        #expect(example.rowCount == [2, 1, 0, 4] && example.colCount == [2, 2, 1, 2])
    }

    /// What the scatter does with a row the build never makes. A stored zero is marked: the
    /// mark says that the row holds an entry, not that its value is not zero. A row that
    /// holds a position twice loads the sum, as `denseMatrix()` reads it, and lists the
    /// position once, so clearing still puts everything back.
    @Test func theScatterMarksAStoredZeroAndAddsADoubledPosition() {
        var odd = handBuilt([[4, 0, 5, 0], [0, 1, 0, 0], [0, 0, 2, 0], [0, 0, 0, 3]])
        odd.rows[0][1].value = 0
        odd.loadPivotRow(0)
        #expect(odd.scatter == [4, 0, 0, 0])
        #expect(odd.scatterMark == [true, false, true, false], "the stored zero of position 2 is marked")
        #expect(odd.scatterLoaded == [0, 2])
        odd.clearPivotRow()
        #expect(odd.scatterMark == [false, false, false, false] && odd.scatterLoaded == [])
        var doubled = Workspace(m: 4)
        doubled.rows[2] = [
            Workspace.Entry(position: 3, value: 1.5), Workspace.Entry(position: 0, value: -2),
            Workspace.Entry(position: 3, value: 0.25),
        ]
        doubled.loadPivotRow(2)
        #expect(doubled.scatter == [-2, 0, 0, 1.75], "the two entries of position 3 add up")
        #expect(doubled.scatter == doubled.denseMatrix()[2])
        #expect(doubled.scatterMark == [true, false, false, true])
        #expect(doubled.scatterLoaded == [3, 0], "each position once, in the row's order")
        doubled.clearPivotRow()
        #expect(doubled.scatter == [0, 0, 0, 0])
        #expect(doubled.scatterMark == [false, false, false, false] && doubled.scatterLoaded == [])
    }

    /// After pivots a row holds its active entries alone, so that is what is loaded: nothing
    /// for a row that is pivoted and nothing in a position that is pivoted.
    @Test func theScatterLoadsTheActiveEntriesOfARow() {
        var loadedEntries = 0
        for (label, _, lp, basic) in mixedBasisCases() {
            var workspace = Workspace(basic: basic, lp: lp)
            workspace.seedSingletonQueues()
            _ = workspace.runSingletons()
            let dense = workspace.denseMatrix()
            var wrong: [Int] = []
            for i in 0..<lp.m {
                workspace.loadPivotRow(Int32(i))
                if workspace.scatter != dense[i] || workspace.scatterMark != dense[i].map({ $0 != 0 }) { wrong.append(i) }
                if !workspace.rowActive[i] && !workspace.scatterLoaded.isEmpty { wrong.append(i) }
                if workspace.scatterLoaded.contains(where: { !workspace.positionActive[Int($0)] }) { wrong.append(i) }
                loadedEntries += workspace.scatterLoaded.count
            }
            workspace.clearPivotRow()
            #expect(wrong == [], "\(label): rows whose load is not the active row")
            #expect(workspace.scatter == [Double](repeating: 0, count: lp.m), "\(label): cleared")
            #expect(!workspace.scatterMark.contains(true) && workspace.scatterMark.count == lp.m, "\(label): cleared")
            expectConsistent(workspace, label)
        }
        #expect(loadedEntries > 0, "no basis of the family leaves an active entry")
    }
}

/// The fields in which two workspaces differ, by name. Values are compared bit for bit: a
/// NaN equals itself, and 0 differs from −0.
private func differences(_ a: Workspace, _ b: Workspace) -> [String] {
    func positions(_ lists: [[Workspace.Entry]]) -> [[Int32]] { lists.map { $0.map(\.position) } }
    func bits(_ lists: [[Workspace.Entry]]) -> [[UInt64]] { lists.map { $0.map(\.value.bitPattern) } }
    var names: [String] = []
    if positions(a.rows) != positions(b.rows) || bits(a.rows) != bits(b.rows) { names.append("rows") }
    if a.positionRows != b.positionRows { names.append("positionRows") }
    if a.rowCount != b.rowCount { names.append("rowCount") }
    if a.colCount != b.colCount { names.append("colCount") }
    if a.largest.bitPattern != b.largest.bitPattern { names.append("largest") }
    if a.rowActive != b.rowActive { names.append("rowActive") }
    if a.positionActive != b.positionActive { names.append("positionActive") }
    if a.pivots.map(\.row) != b.pivots.map(\.row) || a.pivots.map(\.position) != b.pivots.map(\.position) {
        names.append("pivots")
    }
    if a.pivots.map(\.value.bitPattern) != b.pivots.map(\.value.bitPattern) { names.append("pivot values") }
    if a.lEtas.map(\.pivotRow) != b.lEtas.map(\.pivotRow) || a.lEtas.map(\.rows) != b.lEtas.map(\.rows) {
        names.append("lEtas")
    }
    let multipliersOfA = a.lEtas.map { $0.multipliers.map(\.bitPattern) }
    let multipliersOfB = b.lEtas.map { $0.multipliers.map(\.bitPattern) }
    if multipliersOfA != multipliersOfB { names.append("multipliers") }
    if positions(a.uRows) != positions(b.uRows) || bits(a.uRows) != bits(b.uRows) { names.append("uRows") }
    if a.positionQueue != b.positionQueue { names.append("positionQueue") }
    if a.rowQueue != b.rowQueue { names.append("rowQueue") }
    if a.scatter.map(\.bitPattern) != b.scatter.map(\.bitPattern) { names.append("scatter") }
    if a.scatterMark != b.scatterMark || a.scatterLoaded != b.scatterLoaded { names.append("scatter marks") }
    if a.fillRatio.bitPattern != b.fillRatio.bitPattern || a.factorized != b.factorized { names.append("fillRatio") }
    return names
}

extension SparseLUTests {
    // MARK: LU-04.2

    /// The row's test (E4): on a row with one entry the elimination step is the singleton
    /// pivot, value for value: the same pivot, eta and U row, and the same workspace after
    /// each of the four pivots of the lower triangle, whatever the order inside the lists.
    @Test func eliminationOnASingletonRowEqualsTheSingletonPivot() {
        let triangle = handBuilt([[2, 0, 0, 0], [1, 3, 0, 0], [4, 5, 6, 0], [7, 8, 9, 10]])
        var byElimination = triangle
        var bySingleton = triangle
        for step in 0..<4 {
            let eliminated = byElimination.eliminate(row: Int32(step), position: Int32(step))
            let pivoted = bySingleton.pivotRowSingleton(Int32(step))
            #expect(eliminated && pivoted, "pivot \(step)")
            #expect(differences(byElimination, bySingleton) == [], "after pivot \(step)")
            expectConsistent(byElimination, "after pivot \(step)")
        }
        #expect(byElimination.pivots.map(\.row) == [0, 1, 2, 3])
        #expect(byElimination.pivots.map(\.position) == [0, 1, 2, 3])
        #expect(byElimination.pivots.map(\.value) == [2, 3, 6, 10])
        #expect(byElimination.lEtas.map(\.pivotRow) == [0, 1, 2, 3])
        #expect(byElimination.lEtas.map(\.rows) == [[1, 2, 3], [2, 3], [3], []])
        #expect(byElimination.lEtas.map(\.multipliers) == [[0.5, 2, 3.5], [5.0 / 3.0, 8.0 / 3.0], [1.5], []])
        #expect(byElimination.uRows.map { $0.map(\.position) } == [[0], [1], [2], [3]])
        #expect(byElimination.uRows.map { $0.map(\.value) } == [[2], [3], [6], [10]])
        #expect(byElimination.rowQueue == [1, 2, 3], "each pivot leaves the next row with one entry")
        #expect(byElimination.positionQueue == [], "a row singleton queues no position")
        #expect(byElimination.rows.allSatisfy { $0.isEmpty })
        var steps = 0
        for seed in 0..<5 {
            var mixedByElimination = shuffled(triangle, seed: UInt64(40 + seed))
            var mixedBySingleton = mixedByElimination
            for step in 0..<4 {
                let eliminated = mixedByElimination.eliminate(row: Int32(step), position: Int32(step))
                let pivoted = mixedBySingleton.pivotRowSingleton(Int32(step))
                if eliminated && pivoted { steps += 1 }
                #expect(differences(mixedByElimination, mixedBySingleton) == [], "shuffle \(seed), after pivot \(step)")
            }
        }
        #expect(steps == 20, "every pivot of every shuffle was taken both ways")
    }

    /// E3: on the one entry of a position the step is the position's singleton pivot, value
    /// for value: an empty eta, the row as it stands in U, and the positions it leaves with
    /// one entry queued in the row's order.
    @Test func eliminationOnAPositionSingletonEqualsThePositionPivot() {
        let triangle = handBuilt([[2, 1, 0, 3], [0, 4, 5, 0], [0, 0, 6, 7], [0, 0, 0, 8]])
        var byElimination = triangle
        var bySingleton = triangle
        for step in 0..<4 {
            let eliminated = byElimination.eliminate(row: Int32(step), position: Int32(step))
            let pivoted = bySingleton.pivotPositionSingleton(Int32(step))
            #expect(eliminated && pivoted, "pivot \(step)")
            #expect(differences(byElimination, bySingleton) == [], "after pivot \(step)")
            expectConsistent(byElimination, "after pivot \(step)")
        }
        #expect(byElimination.pivots.map(\.value) == [2, 4, 6, 8])
        #expect(byElimination.lEtas.count == 4 && byElimination.lEtas.allSatisfy { $0.rows.isEmpty && $0.multipliers.isEmpty })
        #expect(byElimination.uRows.map { $0.map(\.position) } == [[0, 1, 3], [1, 2], [2, 3], [3]])
        #expect(byElimination.uRows.map { $0.map(\.value) } == [[2, 1, 3], [4, 5], [6, 7], [8]])
        #expect(byElimination.positionQueue == [1, 2, 3], "each pivot leaves the next position with one entry")
        #expect(byElimination.rowQueue == [], "a position singleton queues no row")
        // Two positions left with one entry by one pivot are queued in the row's order.
        var wide = handBuilt([[2, 3, 1], [0, 4, 0], [0, 0, 5]])
        wide.rows[0].swapAt(1, 2)
        var widePivoted = wide
        let eliminated = wide.eliminate(row: 0, position: 0)
        let pivoted = widePivoted.pivotPositionSingleton(0)
        #expect(eliminated && pivoted)
        #expect(wide.positionQueue == [2, 1], "the row holds position 2 before position 1")
        #expect(differences(wide, widePivoted) == [])
    }

    /// The first half on a row with more than one entry (E1): the pivot, the U row (the row
    /// as it stood, the pivot's entry among the others, in the row's order) and the eta
    /// (`a_kj / a_ij` for every other active row with an entry in j, in the order of the
    /// position's list). Those rows lose the entry; i and j are no longer active. The
    /// example has no fill: the rows of the eta hold an entry wherever the pivot row does.
    @Test func theFirstHalfRecordsThePivotTheURowAndTheEta() {
        // The pivot is the 8 of (0, 2). Rows 1 and 3 hold an entry in position 2; row 2 does not.
        var workspace = handBuilt([[4, 0, 8, 2], [1, 5, -4, 3], [6, 7, 0, 0], [3, 0, 2, 1]])
        let took = workspace.eliminate(row: 0, position: 2)
        #expect(took)
        #expect(workspace.pivots.map(\.row) == [0] && workspace.pivots.map(\.position) == [2])
        #expect(workspace.pivots.map(\.value) == [8])
        #expect(workspace.uRows.map { $0.map(\.position) } == [[0, 2, 3]])
        #expect(workspace.uRows.map { $0.map(\.value) } == [[4, 8, 2]])
        #expect(workspace.lEtas.map(\.pivotRow) == [0])
        #expect(workspace.lEtas.map(\.rows) == [[1, 3]])
        #expect(workspace.lEtas.map(\.multipliers) == [[-0.5, 0.25]])
        #expect(workspace.rowActive == [false, true, true, true])
        #expect(workspace.positionActive == [true, true, false, true])
        #expect(workspace.rows[0].isEmpty)
        #expect(workspace.rows.allSatisfy { row in !row.contains { $0.position == 2 } }, "no row keeps an entry in position 2")
        #expect(workspace.positionRows[2] == [0, 1, 3], "the position's list is not touched")
        #expect(workspace.rows.map { $0.map(\.position) } == [[], [0, 1, 3], [0, 1], [0, 3]])
        #expect(workspace.rows[2].map(\.value) == [6, 7], "row 2 is not in the eta and does not change")
        #expect(workspace.rowCount == [0, 3, 2, 2])
        #expect(workspace.colCount == [3, 2, 0, 2])
        #expect(workspace.positionQueue == [] && workspace.rowQueue == [], "nothing is left with one entry")
        expectConsistent(workspace, "after the pivot (0, 2)")
    }

    /// What the step leaves with one entry is queued, as the singleton pivots do: the
    /// positions of the pivot row, then the rows of the eta. What it leaves with no entry
    /// stays active and is not queued (the matrix is singular).
    @Test func theFirstHalfQueuesWhatIsLeftWithOneEntry() {
        var workspace = handBuilt([[2, 4, 0], [1, 5, 0], [0, 0, 7]])
        let took = workspace.eliminate(row: 0, position: 0)
        #expect(took)
        #expect(workspace.lEtas.map(\.rows) == [[1]] && workspace.lEtas.map(\.multipliers) == [[0.5]])
        #expect(workspace.rowCount == [0, 1, 1] && workspace.colCount == [0, 1, 1])
        #expect(workspace.positionQueue == [1], "position 1 is left with the entry of row 1; position 2 did not change")
        #expect(workspace.rowQueue == [1], "row 1 is left with its entry in position 1; row 2 did not change")
        expectConsistent(workspace, "after the pivot (0, 0)")
        var twins = handBuilt([[2, 0], [3, 0]])
        let one = twins.eliminate(row: 0, position: 0)
        #expect(one)
        #expect(twins.lEtas.map(\.multipliers) == [[1.5]])
        #expect(twins.rowCount == [0, 0] && twins.colCount == [0, 0])
        #expect(twins.rowActive == [false, true] && twins.positionActive == [false, true])
        #expect(twins.rowQueue == [] && twins.positionQueue == [], "a row and a position with no entry are not queued")
        expectConsistent(twins, "two rows in one position")
    }

    /// The step is refused, and nothing changes, when the row or the position is no longer
    /// active, when the row holds no entry in the position, and when the entry cannot be a
    /// pivot as the singleton pivots judge it (E8 (d): a stored zero eliminates nothing; a
    /// NaN; a magnitude below the floor the caller gives).
    @Test func anEliminationThatCannotPivotChangesNothing() {
        let start = handBuilt([[2, 1, 0], [4, 3, 3], [0, 7, 9]])
        var absent = start
        let noEntry = absent.eliminate(row: 0, position: 2)
        #expect(!noEntry, "row 0 holds no entry in position 2")
        #expect(differences(absent, start) == [])
        let trials: [(value: Double, floor: Double, pivots: Bool)] = [
            (0, 0, false), (-0.0, 0, false), (.nan, 0, false), (2, 3, false), (2, 2, true), (-2, 2, true), (2, 0, true),
        ]
        for (value, floor, pivots) in trials {
            var trial = start
            trial.rows[0][0].value = value
            let before = trial
            let took = trial.eliminate(row: 0, position: 0, floor: floor)
            #expect(took == pivots, "value \(value), floor \(floor)")
            #expect((differences(trial, before) == []) == !pivots, "value \(value), floor \(floor): the workspace")
            #expect(trial.pivots.count == (pivots ? 1 : 0), "value \(value), floor \(floor): pivots")
        }
        var pivoted = start
        let first = pivoted.eliminate(row: 0, position: 0)
        #expect(first)
        let after = pivoted
        let rowGone = pivoted.eliminate(row: 0, position: 1)
        let positionGone = pivoted.eliminate(row: 1, position: 0)
        #expect(!rowGone && !positionGone, "a pivoted row and a pivoted position")
        #expect(differences(pivoted, after) == [])
        var flagged = start
        flagged.rowActive[1] = false
        let inactiveRow = flagged.eliminate(row: 1, position: 1)
        flagged.rowActive[1] = true
        flagged.positionActive[1] = false
        let inactivePosition = flagged.eliminate(row: 1, position: 1)
        #expect(!inactiveRow && !inactivePosition, "a row and a position made inactive by their flags")
        #expect(flagged.pivots.isEmpty && flagged.rowCount == start.rowCount && flagged.colCount == start.colCount)
    }
}

/// One elimination step on a dense matrix, with the arithmetic of the step (E1): the
/// multiplier `a_kj / a_ij`, then `a_kp − multiplier · a_ip` for every other row. Row i and
/// position j are zero afterwards: they are no longer active. A row with a zero in position
/// j has the multiplier 0 and does not change.
private func denseStep(_ a: [[Double]], row i: Int, position j: Int) -> [[Double]] {
    var next = a
    for k in a.indices where k != i {
        let multiplier = a[k][j] / a[i][j]
        for p in a[k].indices { next[k][p] = a[k][p] - multiplier * a[i][p] }
        next[k][j] = 0
    }
    for p in a[i].indices { next[i][p] = 0 }
    return next
}

extension SparseLUTests {
    // MARK: LU-04.3

    /// The row's test, on the dense matrix of E7: rows (2,1,1), (4,3,3), (8,7,9) with the
    /// pivot (0, 0) have the multipliers 2 and 4 and leave the Schur complement
    /// [[1,1],[3,5]], exactly in doubles. Then a pivot that is not in the corner, against
    /// the dense step, to 1e-14.
    @Test func oneEliminationLeavesTheSchurComplement() {
        let b: [[Double]] = [[2, 1, 1], [4, 3, 3], [8, 7, 9]]
        var workspace = handBuilt(b)
        let took = workspace.eliminate(row: 0, position: 0)
        #expect(took)
        #expect(workspace.lEtas.map(\.rows) == [[1, 2]])
        #expect(workspace.lEtas.map(\.multipliers) == [[2, 4]])
        #expect(workspace.uRows.map { $0.map(\.value) } == [[2, 1, 1]])
        let active = workspace.denseMatrix()
        #expect(largestDifference(active, [[0, 0, 0], [0, 1, 1], [0, 3, 5]]) <= 1e-14)
        #expect(active == [[0, 0, 0], [0, 1, 1], [0, 3, 5]], "exact in doubles (E7)")
        #expect(workspace.rows.map { $0.map(\.position) } == [[], [1, 2], [1, 2]], "the entries changed in place")
        #expect(workspace.rowCount == [0, 2, 2] && workspace.colCount == [0, 2, 2])
        #expect(workspace.positionRows == [[0, 1, 2], [0, 1, 2], [0, 1, 2]], "no fill: no list grows")
        #expect(workspace.scatter == [0, 0, 0] && workspace.scatterMark == [false, false, false])
        #expect(workspace.scatterLoaded == [], "the pivot row is cleared at the end of the step")
        #expect(largestDifference(recoveredRows(workspace), b) == 0, "E1: every row of B from its reduced row, its multiplier and the U row")
        expectConsistent(workspace, "after the pivot (0, 0)")
        var middle = handBuilt(b)
        let again = middle.eliminate(row: 2, position: 1)
        #expect(again)
        #expect(middle.lEtas.map(\.rows) == [[0, 1]])
        #expect(middle.lEtas.map(\.multipliers) == [[1.0 / 7.0, 3.0 / 7.0]])
        #expect(middle.uRows.map { $0.map(\.position) } == [[0, 1, 2]] && middle.uRows.map { $0.map(\.value) } == [[8, 7, 9]])
        #expect(largestDifference(middle.denseMatrix(), denseStep(b, row: 2, position: 1)) <= 1e-14)
        let exact: [[Double]] = [[2 - 8.0 / 7.0, 0, 1 - 9.0 / 7.0], [4 - 24.0 / 7.0, 0, 3 - 27.0 / 7.0], [0, 0, 0]]
        #expect(largestDifference(middle.denseMatrix(), exact) <= 1e-14, "the Schur complement of the 7")
        #expect(largestDifference(recoveredRows(middle), b) <= 1e-14)
        expectConsistent(middle, "after the pivot (2, 1)")
    }

    /// Fill and the update in place (E1, E5): an entry changes only in a row of the eta and
    /// in a position where the pivot row holds an entry. Where the row holds an entry
    /// already, it changes in place and keeps its slot; where it holds none, the product is
    /// appended to the row, in the order of the pivot row's entries, and the row to the
    /// position's list; both counts follow.
    @Test func fillIsAppendedToTheRowAndToThePositionsList() {
        // The pivot is the 4 of (0, 1). Rows 1 and 3 hold an entry in position 1.
        let b: [[Double]] = [[3, 4, 0, 2, 5], [0, 8, 1, 0, 0], [6, 0, 7, 0, 9], [1, -2, 0, 0, 3], [0, 0, 2, 1, 4]]
        var workspace = handBuilt(b)
        let took = workspace.eliminate(row: 0, position: 1)
        #expect(took)
        #expect(workspace.lEtas.map(\.rows) == [[1, 3]] && workspace.lEtas.map(\.multipliers) == [[2, -0.5]])
        #expect(workspace.uRows.map { $0.map(\.value) } == [[3, 4, 2, 5]])
        // Row 1 held (8, 1) in positions 1 and 2: the 1 stays, three entries are fill.
        #expect(workspace.rows[1].map(\.position) == [2, 0, 3, 4])
        #expect(workspace.rows[1].map(\.value) == [1, -6, -4, -10])
        // Row 3 held (1, −2, 3) in positions 0, 1 and 4: two change in place, one is fill.
        #expect(workspace.rows[3].map(\.position) == [0, 4, 3])
        #expect(workspace.rows[3].map(\.value) == [2.5, 5.5, 1])
        // Rows 2 and 4 hold no entry in position 1: they do not change.
        #expect(workspace.rows[2].map(\.position) == [0, 2, 4] && workspace.rows[2].map(\.value) == [6, 7, 9])
        #expect(workspace.rows[4].map(\.position) == [2, 3, 4] && workspace.rows[4].map(\.value) == [2, 1, 4])
        #expect(workspace.positionRows == [[0, 2, 3, 1], [0, 1, 3], [1, 2, 4], [0, 4, 1, 3], [0, 2, 3, 4, 1]])
        #expect(workspace.rowCount == [0, 4, 3, 3, 3])
        #expect(workspace.colCount == [3, 0, 3, 3, 4])
        let expected: [[Double]] = [[0, 0, 0, 0, 0], [-6, 0, 1, -4, -10], [6, 0, 7, 0, 9], [2.5, 0, 0, 1, 5.5], [0, 0, 2, 1, 4]]
        #expect(workspace.denseMatrix() == expected)
        #expect(denseStep(b, row: 0, position: 1) == expected, "the dense step is the same step")
        #expect(largestDifference(recoveredRows(workspace), b) == 0)
        #expect(workspace.positionQueue == [] && workspace.rowQueue == [])
        #expect(workspace.scatterLoaded == [] && !workspace.scatterMark.contains(true))
        #expect(workspace.scatter == [0, 0, 0, 0, 0])
        expectConsistent(workspace, "after the pivot (0, 1)")
    }

    /// Fill is appended to the position's list without a search, and the list is lazy (it
    /// may still name a row that lost its entry there): after a fill it can name a row
    /// twice. The counts, `columnMax`, `entry` and `choosePivot` read the row's entry once,
    /// and a later pivot in the position gives the row one multiplier.
    @Test func fillIntoAPositionThatStillNamesTheRowListsItTwice() {
        // Row 1 loses its entry in position 2 by hand, as a drop takes it: out of the row
        // and of both counts, not out of the list. The pivot (0, 0) fills (1, 2) again.
        var workspace = handBuilt([[2, 0, 4, 0], [1, 3, 9, 0], [0, 5, 6, 1], [0, 0, 7, 8]])
        workspace.rows[1].removeLast()
        workspace.rowCount[1] -= 1
        workspace.colCount[2] -= 1
        #expect(workspace.positionRows[2] == [0, 1, 2, 3] && workspace.colCount[2] == 3)
        let took = workspace.eliminate(row: 0, position: 0)
        #expect(took)
        #expect(workspace.rows[1].map(\.position) == [1, 2] && workspace.rows[1].map(\.value) == [3, -2], "the fill is appended to the row")
        #expect(workspace.positionRows[2] == [0, 1, 2, 3, 1], "and the row to the list, which names it twice")
        #expect(workspace.rowCount == [0, 2, 3, 2])
        #expect(workspace.colCount == [0, 2, 3, 2])
        #expect(workspace.columnMax(2) == 7)
        #expect(workspace.entry(row: 1, position: 2) == -2)
        #expect(workspace.sparsestPositions() == [1, 3, 2])
        let chosen = pivotText(workspace.choosePivot(singularityTolerance: 1e-11))
        #expect(chosen == referencePivot(workspace, threshold: 0.1, tolerance: 1e-11), "the choice is the one the dense matrix gives")
        expectConsistent(workspace, "after the fill")
        // A pivot in that position: row 1 is named twice and gets one multiplier.
        let before = workspace.denseMatrix()
        let next = workspace.eliminate(row: 3, position: 2)
        #expect(next)
        #expect(workspace.lEtas[1].rows == [1, 2])
        #expect(workspace.lEtas[1].multipliers == [-2.0 / 7.0, 6.0 / 7.0])
        #expect(largestDifference(workspace.denseMatrix(), denseStep(before, row: 3, position: 2)) == 0)
        #expect(workspace.rowCount == [0, 2, 2, 0] && workspace.colCount == [0, 2, 0, 2])
        expectConsistent(workspace, "after the pivot in the position")
    }

    /// Every nucleus of the family of order 40 or less, eliminated to the end by
    /// `choosePivot` and `eliminate` alone. After each step the active matrix is the dense
    /// step on the matrix before it (to 1e-14), the counts are its nonzeros, the entries
    /// gained stay within E5's bound and the scatter is cleared; the multipliers stay within
    /// E6's bound; at the end every row is pivoted and the rows of B come back from the
    /// multipliers and the U rows (E1).
    @Test func everyStepOnTheFamilyIsTheDenseStep() {
        var steps = 0
        var gainedInAll = 0
        var largestMultiplier = 0.0
        for (label, _, lp, basic) in mixedBasisCases() where lp.m <= 40 {
            var workspace = Workspace(basic: basic, lp: lp)
            let m = lp.m
            let b = workspace.denseMatrix()
            workspace.seedSingletonQueues()
            _ = workspace.runSingletons()
            var wrong: [String] = []
            while wrong.isEmpty, let pivot = workspace.choosePivot(singularityTolerance: 1e-11) {
                let i = Int(pivot.row)
                let j = Int(pivot.position)
                let before = workspace.denseMatrix()
                let entriesBefore = workspace.rowCount.reduce(0, +)
                let leaving = workspace.rowCount[i] + workspace.colCount[j] - 1
                let bound = (workspace.rowCount[i] - 1) * (workspace.colCount[j] - 1)
                let took = workspace.eliminate(row: pivot.row, position: pivot.position)
                let step = "step \(workspace.pivots.count)"
                guard took else {
                    wrong.append("\(step): refused")
                    break
                }
                steps += 1
                let after = workspace.denseMatrix()
                if largestDifference(after, denseStep(before, row: i, position: j)) > 1e-14 {
                    wrong.append("\(step): not the dense step")
                }
                let gained = workspace.rowCount.reduce(0, +) - (entriesBefore - leaving)
                if gained > bound { wrong.append("\(step): \(gained) entries gained, E5 allows \(bound)") }
                gainedInAll += max(gained, 0)
                for k in 0..<m {
                    if workspace.rowCount[k] != after[k].count(where: { $0 != 0 }) { wrong.append("\(step): rowCount of row \(k)") }
                    let inPosition = (0..<m).count(where: { after[$0][k] != 0 })
                    if workspace.colCount[k] != inPosition { wrong.append("\(step): colCount of position \(k)") }
                }
                if let eta = workspace.lEtas.last {
                    for multiplier in eta.multipliers { largestMultiplier = max(largestMultiplier, multiplier.magnitude) }
                }
                if !workspace.scatterLoaded.isEmpty || workspace.scatterMark.contains(true) || workspace.scatter.contains(where: { $0 != 0 }) {
                    wrong.append("\(step): the scatter is not cleared")
                }
            }
            #expect(wrong == [], "\(label)")
            #expect(workspace.pivots.count == m, "\(label): every row is pivoted")
            #expect(largestDifference(recoveredRows(workspace), b) <= 1e-10, "\(label): the rows of B from the factors (E1)")
            expectConsistent(workspace, label)
        }
        #expect(steps > 20, "the family has elimination steps")
        #expect(gainedInAll > 0, "no step of the family fills")
        #expect(largestMultiplier > 0 && largestMultiplier <= 10.000001, "E6: the threshold bounds the multipliers by 10")
    }
}

extension SparseLUTests {
    // MARK: LU-04.4

    /// The row's test, on the second example of E7: rows (2,1,0), (4,2,1), (0,1,1) with the
    /// pivot (0, 0). The update of row 1 in position 1 is 2 − 2·1 = 0 exactly: the entry is
    /// removed with its counts, and what that leaves with one entry is queued: row 1 (its 1
    /// in position 2) and position 1 (the 1 of row 2). The singleton phase goes on from there.
    @Test func aCancelledEntryIsDroppedAndQueuesASingleton() {
        let b: [[Double]] = [[2, 1, 0], [4, 2, 1], [0, 1, 1]]
        var workspace = handBuilt(b)
        let took = workspace.eliminate(row: 0, position: 0)
        #expect(took)
        #expect(workspace.lEtas.map(\.rows) == [[1]] && workspace.lEtas.map(\.multipliers) == [[2]])
        #expect(workspace.rows.map { $0.map(\.position) } == [[], [2], [1, 2]], "row 1 lost its entry in position 1")
        #expect(workspace.rows.map { $0.map(\.value) } == [[], [1], [1, 1]])
        #expect(workspace.rowCount == [0, 1, 2])
        #expect(workspace.colCount == [0, 1, 2])
        #expect(workspace.rowQueue == [1])
        #expect(workspace.positionQueue == [1])
        #expect(workspace.positionRows[1] == [0, 1, 2], "the list of position 1 still names row 1")
        #expect(workspace.columnMax(1) == 1)
        #expect(workspace.entry(row: 1, position: 1) == nil)
        #expect(workspace.denseMatrix() == [[0, 0, 0], [0, 0, 1], [0, 1, 1]])
        #expect(largestDifference(recoveredRows(workspace), b) == 0, "a drop of exactly 0 is no error (E8 (c))")
        expectConsistent(workspace, "after the pivot (0, 0)")
        let taken = workspace.runSingletons()
        #expect(taken == 2, "position 1 (the entry of row 2), then position 2 (the entry of row 1)")
        #expect(workspace.pivots.map(\.row) == [0, 2, 1])
        #expect(workspace.pivots.map(\.position) == [0, 1, 2])
        #expect(workspace.pivots.map(\.value) == [2, 1, 1])
        #expect(workspace.uRows.map { $0.map(\.value) } == [[2, 1], [1, 1], [1]])
        #expect(workspace.lEtas.map(\.rows) == [[1], [], []])
        #expect(largestDifference(recoveredRows(workspace), b) == 0)
        expectConsistent(workspace, "after the singletons")
    }

    /// "Below" is strict, the tolerance is absolute and it is the argument; the default is
    /// 1e-14. An updated entry of exactly zero goes at any tolerance. A dropped entry is an
    /// error of exactly its value in the row recovered from the factors (E8 (c)).
    @Test func anEntryBelowTheDropToleranceIsRemovedAndOneAtItStays() {
        #expect(NumericsConstants.sparseLUDropTolerance == 1e-14)
        // Row 1 is (1, 1 + delta, 5) and the pivot row (1, 1, 0): the update in position 1 is
        // delta, exactly.
        let trials: [(delta: Double, tolerance: Double?, dropped: Bool)] = [
            (0x1p-46, nil, false), (0x1p-47, nil, true), (-0x1p-47, nil, true), (-0x1p-46, nil, false),
            (0x1p-46, 0x1p-46, false), (0x1p-46, (0x1p-46).nextUp, true),
            (0.25, 0.5, true), (-0.25, 0.25, false), (0x1p-47, 0, false),
            (0, nil, true), (0, 0, true), (0, -1, true),
        ]
        for (delta, tolerance, dropped) in trials {
            let label = "delta \(delta), tolerance \(tolerance.map { "\($0)" } ?? "the default")"
            let b: [[Double]] = [[1, 1, 0], [1, 1 + delta, 5], [0, 3, 4]]
            var workspace = handBuilt(b)
            let took: Bool
            if let tolerance {
                took = workspace.eliminate(row: 0, position: 0, dropTolerance: tolerance)
            } else {
                took = workspace.eliminate(row: 0, position: 0)
            }
            #expect(took, "\(label)")
            #expect(workspace.rows[1].map(\.position) == (dropped ? [2] : [1, 2]), "\(label): the row")
            #expect(workspace.rows[1].map(\.value) == (dropped ? [5] : [delta, 5]), "\(label): the values")
            #expect(workspace.rowCount == [0, dropped ? 1 : 2, 2], "\(label): rowCount")
            #expect(workspace.colCount == [0, dropped ? 1 : 2, 2], "\(label): colCount")
            #expect(workspace.rowQueue == (dropped ? [1] : []), "\(label): rowQueue")
            #expect(workspace.positionQueue == (dropped ? [1] : []), "\(label): positionQueue")
            #expect(workspace.positionRows[1] == [0, 1, 2], "\(label): the list is not touched")
            let recovered = recoveredRows(workspace)
            #expect(b[1][1] - recovered[1][1] == (dropped ? delta : 0), "\(label): the error is the dropped value")
            #expect(largestDifference(recovered, b) == (dropped ? delta.magnitude : 0), "\(label): and it is the only error")
            expectConsistent(workspace, label)
        }
    }

    /// The same rule for fill: a product below the tolerance, or exactly zero, is not
    /// appended, to the row or to the position's list. So a stored zero (in the pivot row,
    /// or as the entry that gives the multiplier) never spreads.
    @Test func fillBelowTheDropToleranceIsNotAppended() {
        // The fill of row 1 would be −4 · 2⁻⁵⁰ = −2⁻⁴⁸ (about 3.6e-15) in position 1 and −8
        // in position 2.
        let b: [[Double]] = [[1, 0x1p-50, 2], [4, 0, 0], [0, 1, 1]]
        var workspace = handBuilt(b)
        let took = workspace.eliminate(row: 0, position: 0)
        #expect(took)
        #expect(workspace.rows[1].map(\.position) == [2] && workspace.rows[1].map(\.value) == [-8])
        #expect(workspace.positionRows == [[0, 1], [0, 2], [0, 2, 1]], "row 1 is appended to the list of position 2 only")
        #expect(workspace.rowCount == [0, 1, 2] && workspace.colCount == [0, 1, 2])
        #expect(workspace.positionQueue == [1] && workspace.rowQueue == [1])
        #expect(largestDifference(recoveredRows(workspace), b) == 0x1p-48, "the error is the fill that was not kept (E8 (c))")
        expectConsistent(workspace, "a fill below the tolerance")
        var keeping = handBuilt(b)
        let kept = keeping.eliminate(row: 0, position: 0, dropTolerance: 0)
        #expect(kept)
        #expect(keeping.rows[1].map(\.position) == [1, 2] && keeping.rows[1].map(\.value) == [-0x1p-48, -8], "at tolerance 0 it is appended")
        #expect(keeping.positionRows == [[0, 1], [0, 2, 1], [0, 2, 1]])
        #expect(keeping.rowCount == [0, 2, 2] && keeping.colCount == [0, 2, 2])
        #expect(keeping.positionQueue == [] && keeping.rowQueue == [])
        #expect(largestDifference(recoveredRows(keeping), b) == 0)
        // A stored zero in the pivot row: the product is zero, and no fill at any tolerance.
        var zeroInPivotRow = handBuilt([[1, 9, 2], [4, 0, 0], [0, 1, 1]])
        zeroInPivotRow.rows[0][1].value = 0
        let first = zeroInPivotRow.eliminate(row: 0, position: 0, dropTolerance: 0)
        #expect(first)
        #expect(zeroInPivotRow.uRows.map { $0.map(\.value) } == [[1, 0, 2]], "the U row is the row as it stood")
        #expect(zeroInPivotRow.rows[1].map(\.position) == [2] && zeroInPivotRow.rows[1].map(\.value) == [-8])
        #expect(zeroInPivotRow.positionRows[1] == [0, 2])
        expectConsistent(zeroInPivotRow, "a stored zero in the pivot row")
        // A stored zero in the pivot's position: the multiplier is 0, the row keeps its
        // entries and gets no fill.
        var zeroMultiplier = handBuilt([[1, 3, 2], [9, 5, 0], [0, 1, 1]])
        zeroMultiplier.rows[1][0].value = 0
        let second = zeroMultiplier.eliminate(row: 0, position: 0, dropTolerance: 0)
        #expect(second)
        #expect(zeroMultiplier.lEtas.map(\.rows) == [[1]] && zeroMultiplier.lEtas.map(\.multipliers) == [[0]])
        #expect(zeroMultiplier.rows[1].map(\.position) == [1] && zeroMultiplier.rows[1].map(\.value) == [5])
        #expect(zeroMultiplier.positionRows[2] == [0, 2])
        expectConsistent(zeroMultiplier, "a stored zero in the pivot's position")
    }

    /// A row or a position that a drop leaves with no entry while it is still active is the
    /// singular case (E8 (a)): it stays active and nothing is queued for it; reporting it is
    /// group LU-06's.
    @Test func aDropThatEmptiesARowOrAPositionQueuesNothing() {
        // Rows (1, 2), (2, 4): the pivot (0, 0) cancels the 4.
        let b: [[Double]] = [[1, 2], [2, 4]]
        var workspace = handBuilt(b)
        let took = workspace.eliminate(row: 0, position: 0)
        #expect(took)
        #expect(workspace.rows[1].isEmpty && workspace.rowCount == [0, 0] && workspace.colCount == [0, 0])
        #expect(workspace.rowActive == [false, true] && workspace.positionActive == [false, true])
        #expect(workspace.rowQueue == [] && workspace.positionQueue == [])
        #expect(workspace.choosePivot(singularityTolerance: 1e-11) == nil)
        workspace.seedSingletonQueues()
        let taken = workspace.runSingletons()
        #expect(taken == 0 && workspace.pivots.count == 1)
        #expect(largestDifference(recoveredRows(workspace), b) == 0)
        expectConsistent(workspace, "a row and a position with no entry")
        // Rows (1, 2, 0), (2, 4, 3), (0, 0, 5): position 1 is left with no entry, row 1 with one.
        var wider = handBuilt([[1, 2, 0], [2, 4, 3], [0, 0, 5]])
        let again = wider.eliminate(row: 0, position: 0)
        #expect(again)
        #expect(wider.rowCount == [0, 1, 1] && wider.colCount == [0, 0, 2])
        #expect(wider.positionActive == [false, true, true])
        #expect(wider.positionQueue == [], "position 1 has no entry: it is not a singleton")
        #expect(wider.rowQueue == [1])
        expectConsistent(wider, "a position with no entry")
    }

    /// A drop leaves the row in the position's list, and a later step can fill the same
    /// place: the list then names the row twice, and the entry is read once.
    @Test func aDroppedEntryCanComeBackAsFill() {
        let b: [[Double]] = [[1, 1, 0], [1, 1, 2], [0, 3, 4]]
        var workspace = handBuilt(b)
        let first = workspace.eliminate(row: 0, position: 0)
        #expect(first)
        #expect(workspace.rows[1].map(\.position) == [2], "the 1 of (1, 1) cancelled")
        #expect(workspace.positionRows[1] == [0, 1, 2])
        #expect(workspace.positionQueue == [1] && workspace.rowQueue == [1])
        let second = workspace.eliminate(row: 2, position: 2)
        #expect(second)
        #expect(workspace.lEtas[1].rows == [1] && workspace.lEtas[1].multipliers == [0.5])
        #expect(workspace.rows[1].map(\.position) == [1] && workspace.rows[1].map(\.value) == [-1.5], "the fill −0.5 · 3")
        #expect(workspace.positionRows[1] == [0, 1, 2, 1], "the list names row 1 twice")
        #expect(workspace.rowCount == [0, 1, 0] && workspace.colCount == [0, 1, 0])
        #expect(workspace.columnMax(1) == 1.5)
        #expect(workspace.entry(row: 1, position: 1) == -1.5)
        #expect(workspace.positionQueue == [1, 1] && workspace.rowQueue == [1, 1], "queued again: the first naming is taken, the second is stale")
        expectConsistent(workspace, "after the fill")
        let taken = workspace.runSingletons()
        #expect(taken == 1)
        #expect(workspace.pivots.map(\.row) == [0, 2, 1] && workspace.pivots.map(\.position) == [0, 2, 1])
        #expect(workspace.pivots.map(\.value) == [1, 4, -1.5])
        #expect(largestDifference(recoveredRows(workspace), b) == 0)
        expectConsistent(workspace, "after the last pivot")
    }

    /// Matrices of −1, 0 and 1, where updates cancel all the time, eliminated by
    /// `choosePivot` and `eliminate` until no pivot is left (such a matrix can be singular).
    /// After every step the active matrix is the dense step (a dropped entry is below
    /// 1e-14) and the counts are its nonzeros: no cancelled entry stays as a stored zero.
    @Test func cancellationsOnSignMatricesLeaveNoStoredZero() {
        var steps = 0
        var dropped = 0
        var complete = 0
        for trial in 0..<24 {
            var rng = SeededGenerator(seed: UInt64(4400 + trial))
            let m = 6 + trial
            var b = [[Double]](repeating: [Double](repeating: 0, count: m), count: m)
            for i in 0..<m {
                for p in 0..<m where i == p || rng.chance(0.3) { b[i][p] = rng.chance(0.5) ? 1 : -1 }
            }
            var workspace = handBuilt(b)
            var wrong: [String] = []
            while wrong.isEmpty, let pivot = workspace.choosePivot(singularityTolerance: 1e-11) {
                let i = Int(pivot.row)
                let j = Int(pivot.position)
                let before = workspace.denseMatrix()
                let took = workspace.eliminate(row: pivot.row, position: pivot.position)
                let step = "step \(workspace.pivots.count)"
                guard took else {
                    wrong.append("\(step): refused")
                    break
                }
                steps += 1
                let after = workspace.denseMatrix()
                if largestDifference(after, denseStep(before, row: i, position: j)) >= 1e-14 {
                    wrong.append("\(step): not the dense step")
                }
                for k in 0..<m {
                    if workspace.rowCount[k] != after[k].count(where: { $0 != 0 }) { wrong.append("\(step): rowCount of row \(k)") }
                    let inPosition = (0..<m).count(where: { after[$0][k] != 0 })
                    if workspace.colCount[k] != inPosition { wrong.append("\(step): colCount of position \(k)") }
                    for p in 0..<m where k != i && p != j && before[k][p] != 0 && after[k][p] == 0 { dropped += 1 }
                }
            }
            #expect(wrong == [], "trial \(trial), m = \(m)")
            #expect(largestDifference(recoveredRows(workspace), b) <= 1e-12, "trial \(trial): the rows of B from the factors")
            expectConsistent(workspace, "trial \(trial)")
            if workspace.pivots.count == m { complete += 1 }
        }
        #expect(steps > 100, "the family has elimination steps")
        #expect(dropped > 0, "no update of the family cancels")
        #expect(complete > 0, "no matrix of the family is eliminated to the end")
    }
}

/// The factors as lines that do not depend on the order in which the pivots were taken or
/// on the order inside an eta or a U row: one line per pivot, with the bit patterns of the
/// values, sorted.
private func factorLines(_ workspace: Workspace) -> [String] {
    var lines: [String] = []
    for (t, pivot) in workspace.pivots.enumerated() {
        let eta = workspace.lEtas[t]
        let multipliers = zip(eta.rows, eta.multipliers).sorted { $0.0 < $1.0 }.map { "\($0.0):\($0.1.bitPattern)" }
        let entries = workspace.uRows[t].sorted { $0.position < $1.position }.map { "\($0.position):\($0.value.bitPattern)" }
        lines.append("row \(pivot.row) position \(pivot.position) value \(pivot.value.bitPattern) eta \(multipliers) U \(entries)")
    }
    return lines.sorted()
}

extension SparseLUTests {
    // MARK: LU-04.5

    /// The row's test: the dense 3 × 3 and the 4 × 4 and 6 × 6 patterns of LU-03 end with m
    /// pivots. With it: every row and every position is pivoted once, nothing is left
    /// active or queued, the rows of B come back from the factors (E1), and the fill ratio
    /// is the nonzeros of the etas and of the U rows over those of B.
    @Test func smallMatricesFactorCompletely() {
        let matrices: [(label: String, dense: [[Double]])] = [
            ("the dense 3 × 3 of E7", [[2, 1, 1], [4, 3, 3], [8, 7, 9]]),
            ("the 4 × 4 of the Markowitz count", [[6, 2, 0, 5], [5, 1, 0, 7], [0, 0, 4, 3], [0, 9, 8, 1]]),
            ("the 4 × 4 of the column maxima", [[9, 1, 0, 2], [-3, 4, 0, 0], [5, -8, 7, 0], [0, 2, -6, 1]]),
            ("the threshold pattern, corner 0.9", thresholdPattern(corner: 0.9)),
            ("the threshold pattern, corner 1", thresholdPattern(corner: 1)),
            ("the magnitude tie", magnitudeTiePattern(far: -7)),
            ("the position tie", magnitudeTiePattern(far: -2)),
            ("the row tie", rowTiePattern()),
            ("magnitude before row", magnitudeBeforeRowPattern()),
        ]
        for (label, dense) in matrices {
            let m = dense.count
            var workspace = handBuilt(dense)
            let nonzeros = workspace.rowCount.reduce(0, +)
            let count = workspace.factorize(pivotThreshold: 0.1, dropTolerance: 1e-14, singularityTolerance: 1e-11)
            #expect(count == m, "\(label): \(count) pivots of \(m)")
            #expect(workspace.pivots.count == count, "\(label): the count is the pivots'")
            let rowsPivoted = Set(workspace.pivots.map(\.row)).count
            let positionsPivoted = Set(workspace.pivots.map(\.position)).count
            #expect(rowsPivoted == m && positionsPivoted == m, "\(label): every row and every position once")
            #expect(!workspace.rowActive.contains(true) && !workspace.positionActive.contains(true), "\(label): nothing is left active")
            #expect(workspace.rows.allSatisfy { $0.isEmpty }, "\(label): no entry is left")
            #expect(workspace.positionQueue.isEmpty && workspace.rowQueue.isEmpty, "\(label): nothing is queued")
            #expect(largestDifference(recoveredRows(workspace), dense) <= 1e-12, "\(label): the rows of B from the factors")
            #expect(workspace.fillRatio == Double(factorEntries(workspace)) / Double(nonzeros), "\(label): the fill ratio")
            #expect(workspace.fillRatio.isFinite && workspace.fillRatio > 0, "\(label): fill ratio \(workspace.fillRatio)")
            expectConsistent(workspace, label)
        }
    }

    /// `factorize` seeds the queues before its first singleton phase and hands its three
    /// arguments on: the singularity tolerance to the singleton phase and to the search,
    /// the threshold to the search, the drop tolerance to the step.
    @Test func factorizeSeedsTheQueuesAndPassesItsArgumentsOn() {
        // Row 0 is a row singleton far below a tenth of its position's largest entry: the
        // seeded singleton phase takes it first, with multipliers of 1024; the search would
        // not choose it.
        var seeded = handBuilt([[0.0009765625, 0, 0], [1, 2, 3], [1, 4, 5]])
        let three = seeded.factorize(pivotThreshold: 0.1, dropTolerance: 1e-14, singularityTolerance: 1e-11)
        #expect(three == 3)
        #expect(seeded.pivots.first.map { "\($0.row) \($0.position)" } == "0 0")
        #expect(seeded.lEtas.first?.multipliers == [1024, 1024])
        #expect(seeded.fillRatio == 1)
        // The all-logical basis: m position singletons, no eta, no fill.
        let lp = matrixLP(rows: 25, density: 0.3, seed: 1)
        var logical = Workspace(basic: (0..<lp.m).reversed().map { Int32(lp.n + $0) }, lp: lp)
        let all = logical.factorize(pivotThreshold: 0.1, dropTolerance: 1e-14, singularityTolerance: 1e-11)
        #expect(all == 25)
        #expect(logical.lEtas.count == 25 && logical.lEtas.allSatisfy { $0.rows.isEmpty })
        #expect(logical.pivots.allSatisfy { $0.value == -1 })
        #expect(logical.fillRatio == 1)
        // The singularity tolerance reaches the singleton phase: the 0.25 is a singleton,
        // refused at a floor of 0.5 and taken at 0.25 ("below" is strict).
        for (tolerance, expected) in [(0.5, 1), (0.25, 2), (1e-11, 2)] {
            var diagonal = handBuilt([[1, 0], [0, 0.25]])
            let count = diagonal.factorize(pivotThreshold: 0.1, dropTolerance: 1e-14, singularityTolerance: tolerance)
            #expect(count == expected, "singleton phase, singularity tolerance \(tolerance)")
        }
        // It reaches the search (no singleton here), and so does the drop tolerance reach
        // the step: 1.25 − 1 · 1 = 0.25 is dropped at 0.5, and row 1 is left with no entry.
        for (drop, tolerance, expected) in [(1e-14, 1e-11, 2), (1e-14, 2.0, 0), (0.5, 1e-11, 1), (0.25, 1e-11, 2)] {
            var square = handBuilt([[4, 1], [4, 1.25]])
            let count = square.factorize(pivotThreshold: 0.1, dropTolerance: drop, singularityTolerance: tolerance)
            #expect(count == expected, "drop tolerance \(drop), singularity tolerance \(tolerance)")
        }
        // The threshold reaches the search: the corner of 0.9 beside a 10.
        for (threshold, expected) in [(0.1, "0 1"), (0.05, "0 0")] {
            var pattern = handBuilt(thresholdPattern(corner: 0.9))
            let count = pattern.factorize(pivotThreshold: threshold, dropTolerance: 1e-14, singularityTolerance: 1e-11)
            #expect(count == 6, "threshold \(threshold)")
            #expect(pattern.pivots.first.map { "\($0.row) \($0.position)" } == expected, "threshold \(threshold): the first pivot")
        }
    }

    /// The singleton phase runs between two steps of the search: on the second example of
    /// E7 the step on (0, 0) cancels an entry, and the singletons it leaves are taken, by
    /// position and in the order queued, before the search is asked again. And the fill
    /// ratio: the nonzeros of the etas and of the U rows, each U row with its pivot, over
    /// the nonzeros of B: 1 when nothing fills, above 1 with fill, below 1 when an entry
    /// cancels, and 1 for a matrix with no entry.
    @Test func factorizeAlternatesTheSingletonsWithTheSearch() {
        var cancelling = handBuilt([[2, 1, 0], [4, 2, 1], [0, 1, 1]])
        let count = cancelling.factorize(pivotThreshold: 0.1, dropTolerance: 1e-14, singularityTolerance: 1e-11)
        #expect(count == 3)
        #expect(cancelling.pivots.map(\.row) == [0, 2, 1])
        #expect(cancelling.pivots.map(\.position) == [0, 1, 2])
        #expect(cancelling.lEtas.map(\.rows) == [[1], [], []])
        #expect(cancelling.uRows.map { $0.map(\.value) } == [[2, 1], [1, 1], [1]])
        #expect(cancelling.fillRatio == 6.0 / 7.0, "six nonzeros in the factors for the seven of B")
        // Every pivot of this matrix fills: one entry more in the factors than in B.
        var filling = handBuilt([[1, 1, 0], [0, 1, 1], [1, 0, 1]])
        let filled = filling.factorize(pivotThreshold: 0.1, dropTolerance: 1e-14, singularityTolerance: 1e-11)
        #expect(filled == 3)
        #expect(filling.pivots.map(\.row) == [0, 1, 2] && filling.pivots.map(\.position) == [0, 1, 2])
        #expect(filling.pivots.map(\.value) == [1, 1, 2])
        #expect(filling.lEtas.map(\.rows) == [[2], [2], []] && filling.lEtas.map(\.multipliers) == [[1], [-1], []])
        #expect(filling.fillRatio == 7.0 / 6.0)
        var dense = handBuilt([[2, 1, 1], [4, 3, 3], [8, 7, 9]])
        let three = dense.factorize(pivotThreshold: 0.1, dropTolerance: 1e-14, singularityTolerance: 1e-11)
        #expect(three == 3 && dense.fillRatio == 1, "a dense matrix has nowhere to fill")
        var triangle = handBuilt([[2, 0, 0, 0], [1, 3, 0, 0], [4, 5, 6, 0], [7, 8, 9, 10]])
        let four = triangle.factorize(pivotThreshold: 0.1, dropTolerance: 1e-14, singularityTolerance: 1e-11)
        #expect(four == 4 && triangle.fillRatio == 1, "singletons do not fill")
        for m in [0, 3] {
            var empty = Workspace(m: m)
            #expect(empty.fillRatio == 1, "m = \(m): before the call")
            let none = empty.factorize(pivotThreshold: 0.1, dropTolerance: 1e-14, singularityTolerance: 1e-11)
            #expect(none == 0 && empty.fillRatio == 1 && empty.pivots.isEmpty, "m = \(m): a matrix with no entry")
        }
    }

    /// Where no pivot is left, and a second call. The 6 × 6 of LU-03 whose positions 0 to 3
    /// hold entries of 1e-13 beside an 8: at the tolerance 1e-11 two pivots are taken (the 7
    /// of (5, 5), then row 4, which that step leaves with one entry) and the rest is below
    /// the floor. A second call returns the same count and changes nothing, whatever its
    /// arguments. With no floor and no drop the same matrix is factored completely.
    @Test func factorizeStopsWhereNoPivotIsLeftAndRunsOnce() {
        let dense = unusablePattern()
        var workspace = handBuilt(dense)
        #expect(workspace.fillRatio == 1 && !workspace.factorized, "before the call")
        let count = workspace.factorize(pivotThreshold: 0.1, dropTolerance: 1e-14, singularityTolerance: 1e-11)
        #expect(count == 2)
        #expect(workspace.pivots.map(\.row) == [5, 4] && workspace.pivots.map(\.position) == [5, 4])
        #expect(workspace.rowActive == [true, true, true, true, false, false])
        #expect(workspace.positionActive == [true, true, true, true, false, false])
        #expect(workspace.rowCount == [2, 2, 2, 2, 0, 0] && workspace.colCount == [2, 2, 2, 2, 0, 0])
        #expect(workspace.factorized)
        #expect(workspace.fillRatio == Double(factorEntries(workspace)) / 20, "what is factored so far, over the 20 nonzeros of B")
        #expect(largestDifference(recoveredRows(workspace), dense) <= 1e-12)
        expectConsistent(workspace, "two pivots of six")
        let before = workspace
        let again = workspace.factorize(pivotThreshold: 0.5, dropTolerance: 0, singularityTolerance: 0)
        #expect(again == 2)
        #expect(differences(workspace, before) == [], "a second call changes nothing")
        var free = handBuilt(dense)
        let all = free.factorize(pivotThreshold: 0.1, dropTolerance: 0, singularityTolerance: 0)
        #expect(all == 6)
        #expect(largestDifference(recoveredRows(free), dense) <= 1e-9)
        expectConsistent(free, "no floor and no drop")
    }

    /// An entry that an update makes infinite, or NaN, is never a pivot afterwards, in the
    /// singleton phase or in the search, and nothing traps: the factorization ends short of
    /// m with every pivot finite.
    @Test func anEntryThatIsNotFiniteIsNeverAPivot() {
        // The step on (0, 0) has the multiplier −2 for row 1, and 1e308 + 2e308 overflows.
        let overflowing: [[Double]] = [[4e300, 1e308, 0], [-8e300, 1e308, 1e300], [0, 1e300, 2e300]]
        var workspace = handBuilt(overflowing)
        let count = workspace.factorize(pivotThreshold: 0.1, dropTolerance: 1e-14, singularityTolerance: 1e-11)
        #expect(count == 2, "row 1 is left with the infinite entry")
        #expect(workspace.pivots.map(\.row) == [0, 2] && workspace.pivots.map(\.position) == [0, 2])
        #expect(workspace.pivots.allSatisfy { $0.value.isFinite })
        #expect(workspace.rows[1].map(\.position) == [1] && workspace.rows[1].map(\.value) == [.infinity])
        #expect(workspace.rowActive == [false, true, false] && workspace.positionActive == [false, true, false])
        expectConsistent(workspace, "after the overflow")
        // The same step by hand: the entry is there, and a step on it is refused.
        var byHand = handBuilt(overflowing)
        let first = byHand.eliminate(row: 0, position: 0)
        #expect(first)
        #expect(byHand.entry(row: 1, position: 1) == .infinity)
        let onInfinity = byHand.eliminate(row: 1, position: 1)
        #expect(!onInfinity, "an infinite entry is refused as a pivot")
        // The singleton pivots refuse it too.
        var rowSingleton = handBuilt([[5, 0], [3, 4]])
        rowSingleton.rows[0][0].value = .infinity
        let byRow = rowSingleton.pivotRowSingleton(0)
        var positionSingleton = handBuilt([[5, 3], [0, 4]])
        positionSingleton.rows[0][0].value = -.infinity
        let byPosition = positionSingleton.pivotPositionSingleton(0)
        #expect(!byRow && !byPosition, "an infinite singleton is not a pivot")
        #expect(rowSingleton.pivots.isEmpty && positionSingleton.pivots.isEmpty)
        // A matrix that holds an infinity: its largest entry is infinite, and nothing is a pivot.
        var infinite = handBuilt([[.infinity, 1], [1, 2]])
        let none = infinite.factorize(pivotThreshold: 0.1, dropTolerance: 1e-14, singularityTolerance: 1e-11)
        #expect(none == 0 && infinite.pivots.isEmpty)
        // A NaN in B spreads along its row and its position and is never a pivot.
        var holed = handBuilt([[2, 1, 0], [.nan, 3, 1], [0, 1, 4]])
        let two = holed.factorize(pivotThreshold: 0.1, dropTolerance: 1e-14, singularityTolerance: 1e-11)
        #expect(two == 2)
        #expect(holed.pivots.map(\.row) == [2, 1] && holed.pivots.map(\.position) == [2, 1])
        #expect(holed.pivots.allSatisfy { $0.value.isFinite })
        #expect(holed.rows[0].count == 1 && holed.rows[0].allSatisfy { $0.position == 0 && $0.value.isNaN })
        #expect(holed.rowActive == [true, false, false] && holed.positionActive == [true, false, false])
    }

    /// The factors do not depend on the order of the entries inside a row or of the rows
    /// inside a position's list: the same pivots with the same values, the same multiplier
    /// for every row of every eta, the same entries in every U row, bit for bit, and the
    /// same fill ratio. The order in which the pivots are taken may differ (the queues
    /// follow the lists), and so may the order inside an eta or a U row.
    @Test func theFactorsDoNotDependOnInsertionOrder() {
        var cases: [(label: String, built: Workspace)] = [
            ("the dense 3 × 3 of E7", handBuilt([[2, 1, 1], [4, 3, 3], [8, 7, 9]])),
            ("the cancelling 3 × 3 of E7", handBuilt([[2, 1, 0], [4, 2, 1], [0, 1, 1]])),
            ("the filling 3 × 3", handBuilt([[1, 1, 0], [0, 1, 1], [1, 0, 1]])),
            ("the 4 × 4 of the Markowitz count", handBuilt([[6, 2, 0, 5], [5, 1, 0, 7], [0, 0, 4, 3], [0, 9, 8, 1]])),
            ("the threshold pattern, corner 0.9", handBuilt(thresholdPattern(corner: 0.9))),
            ("the threshold pattern, corner 1", handBuilt(thresholdPattern(corner: 1))),
            ("the magnitude tie", handBuilt(magnitudeTiePattern(far: -7))),
            ("the position tie", handBuilt(magnitudeTiePattern(far: -2))),
            ("the row tie", handBuilt(rowTiePattern())),
            ("magnitude before row", handBuilt(magnitudeBeforeRowPattern())),
            ("the unusable pattern", handBuilt(unusablePattern())),
        ]
        for (label, _, lp, basic) in mixedBasisCases() where lp.m <= 40 {
            cases.append((label, Workspace(basic: basic, lp: lp)))
        }
        var reordered = 0
        var otherSequence = 0
        var shuffles = 0
        for (label, built) in cases {
            var reference = built
            let count = reference.factorize(pivotThreshold: 0.1, dropTolerance: 1e-14, singularityTolerance: 1e-11)
            let lines = factorLines(reference)
            #expect(count > 0 && lines.count == count, "\(label): \(count) pivots to compare")
            var different: [String] = []
            for shuffle in 0..<6 {
                var mixed = shuffled(built, seed: UInt64(7000 + shuffle))
                if rowOrders(mixed) != rowOrders(built) { reordered += 1 }
                let again = mixed.factorize(pivotThreshold: 0.1, dropTolerance: 1e-14, singularityTolerance: 1e-11)
                shuffles += 1
                if again != count || factorLines(mixed) != lines { different.append("shuffle \(shuffle): \(again) pivots for \(count), or other factors") }
                if mixed.fillRatio != reference.fillRatio { different.append("shuffle \(shuffle): the fill ratio") }
                if mixed.pivots.map(\.row) != reference.pivots.map(\.row) { otherSequence += 1 }
            }
            #expect(different == [], "\(label)")
        }
        #expect(reordered > 0, "no shuffle changed the order of a row")
        print("LU-04.5 theFactorsDoNotDependOnInsertionOrder: \(otherSequence) of \(shuffles) shuffles took the pivots in another order")
    }

    /// Every basis of the family (order 4 to 160) is factored completely: m pivots, each row
    /// and each position once, the singleton phase first, the rows of B back from the
    /// factors (E1), and a fill ratio of at least 1 that is the count of the factors'
    /// nonzeros over those of B.
    @Test func everyBasisOfTheFamilyFactorsCompletely() {
        var withFill = 0
        var withNucleus = 0
        for (label, _, lp, basic) in mixedBasisCases() {
            var workspace = Workspace(basic: basic, lp: lp)
            let m = lp.m
            let b = workspace.denseMatrix()
            let nonzeros = workspace.rowCount.reduce(0, +)
            var peeled = workspace
            peeled.seedSingletonQueues()
            let singletons = peeled.runSingletons()
            let count = workspace.factorize(pivotThreshold: 0.1, dropTolerance: 1e-14, singularityTolerance: 1e-11)
            #expect(count == m, "\(label): \(count) pivots of \(m)")
            let rowsPivoted = Set(workspace.pivots.map(\.row)).count
            let positionsPivoted = Set(workspace.pivots.map(\.position)).count
            #expect(rowsPivoted == count && positionsPivoted == count, "\(label): each row and each position once")
            #expect(Array(workspace.pivots.prefix(singletons).map(\.row)) == peeled.pivots.map(\.row), "\(label): the singleton phase comes first")
            #expect(largestDifference(recoveredRows(workspace), b) <= 1e-9, "\(label): the rows of B from the factors")
            #expect(workspace.fillRatio == Double(factorEntries(workspace)) / Double(nonzeros), "\(label): the fill ratio")
            #expect(workspace.fillRatio >= 1 && workspace.fillRatio.isFinite, "\(label): fill ratio \(workspace.fillRatio)")
            if workspace.fillRatio > 1 { withFill += 1 }
            if singletons < m { withNucleus += 1 }
            expectConsistent(workspace, label)
        }
        #expect(withFill > 0, "no basis of the family fills")
        #expect(withNucleus > 0, "no basis of the family leaves a nucleus")
    }
}

// MARK: - LU-04.6: the factors reconstruct the basis

/// The random family of the suite (row LU-04.6: "40 random sparse matrices, m from 4 to 160,
/// densities as in `randomBasesMatchDenseSolve`"): one basis for each order 4, 8, …, 160,
/// built as that test builds its own (`matrixLP`, then `mixedBasis`), so every matrix is a
/// basis of a problem and has, in each position, either a column with a dominant entry of
/// magnitude 4 to 9 in the position's row or the −1 of that row's logical.
///
/// The density is the one that test pairs with the first of its sizes (4, 12, 40, 90, 160)
/// at or above the order: 0.5 for order 4; then, by turns, the sparse and the dense one of
/// the size (0.05 and 0.9; 0.1 and 0.6; 0.03 and 0.3; 0.02 and 0.15). The structural share
/// goes through that test's 1.0, 0.7, 0.4, 0.1, two matrices each, so that every share meets
/// both densities. The seeds are 46000 to 46039, none of them a seed of `mixedBasisCases()`:
/// these are 40 other matrices than the 36 of the family above.
private func randomSparseFamily() -> [(label: String, seed: UInt64, lp: CompiledLP, basic: [Int32])] {
    let shares = [1.0, 0.7, 0.4, 0.1]
    var family: [(label: String, seed: UInt64, lp: CompiledLP, basic: [Int32])] = []
    for k in 0..<40 {
        let m = 4 + 4 * k
        let densities: [Double]
        switch m {
        case ...4: densities = [0.5, 0.5]
        case ...12: densities = [0.05, 0.9]
        case ...40: densities = [0.1, 0.6]
        case ...90: densities = [0.03, 0.3]
        default: densities = [0.02, 0.15]
        }
        let density = densities[k % 2]
        let share = shares[(k / 2) % 4]
        let seed = UInt64(46_000 + k)
        let lp = matrixLP(rows: m, density: density, seed: seed)
        let basic = mixedBasis(lp, structural: share, seed: seed &+ 7)
        family.append(("seed \(seed) m=\(m) density=\(density) structural=\(share)", seed, lp, basic))
    }
    return family
}

extension SparseLU.Workspace {
    /// The etas and the U rows expanded into dense L and U, in the pivot order: with T pivots
    /// taken, row s of L and column q of U stand for the row `rowOf[s]` and the basis
    /// position `positionOf[q]` of B, where `rowOf` and `positionOf` list the pivots' rows
    /// and positions in the order they were taken and then, ascending, what has no pivot.
    /// L is m × T: `l[t][t]` is 1 and `l[s][t]` is the multiplier that eta t holds for the
    /// row `rowOf[s]`. U is T × m: `u[t][q]` is the value of U row t in position
    /// `positionOf[q]`. Nothing here asks whether L is lower or U upper triangular: every
    /// multiplier and every entry is put where its own row and position say (two of them in
    /// one place add up), so a test can ask. For tests.
    fileprivate func denseFactors() -> (l: [[Double]], u: [[Double]], rowOf: [Int], positionOf: [Int]) {
        let taken = pivots.count
        var rowOf = pivots.map { Int($0.row) }
        var positionOf = pivots.map { Int($0.position) }
        // Where a row and a position stand in those orders.
        var rowPlace = [Int](repeating: -1, count: m)
        var positionPlace = [Int](repeating: -1, count: m)
        for t in 0..<taken {
            rowPlace[rowOf[t]] = t
            positionPlace[positionOf[t]] = t
        }
        for i in 0..<m where rowPlace[i] < 0 {
            rowPlace[i] = rowOf.count
            rowOf.append(i)
        }
        for p in 0..<m where positionPlace[p] < 0 {
            positionPlace[p] = positionOf.count
            positionOf.append(p)
        }
        var l = [[Double]](repeating: [Double](repeating: 0, count: taken), count: m)
        var u = [[Double]](repeating: [Double](repeating: 0, count: m), count: taken)
        for t in 0..<taken {
            l[t][t] += 1
            for (k, multiplier) in zip(lEtas[t].rows, lEtas[t].multipliers) { l[rowPlace[Int(k)]][t] += multiplier }
            for entry in uRows[t] { u[t][positionPlace[Int(entry.position)]] += entry.value }
        }
        return (l, u, rowOf, positionOf)
    }

    /// The product of the dense factors, given in the order of B: L·U of `denseFactors()` is
    /// P·B·Q in the pivot order, and `denseProduct()[i][p]` is its entry for row i and basis
    /// position p, so it is compared with B as it is (with `denseMatrix()` before the
    /// factorization, with `basisMatrix`), not with a permuted B. After a complete
    /// factorization it is B up to the rounding and the drops. Short of m pivots it is the
    /// product of the factors as far as they go (no test of LU-04.6 reads that case). It is
    /// written apart from `recoveredRows`, which adds the U rows into the rows of B one pivot
    /// at a time and never forms L or U. A zero of L is passed over, so a NaN of U spreads
    /// only into the rows that have a multiplier for it. For tests.
    fileprivate func denseProduct() -> [[Double]] {
        let (l, u, rowOf, positionOf) = denseFactors()
        var product = [[Double]](repeating: [Double](repeating: 0, count: m), count: m)
        for s in 0..<m {
            var row = [Double](repeating: 0, count: m)
            for t in 0..<u.count where l[s][t] != 0 {
                let factor = l[s][t]
                let uRow = u[t]
                for q in 0..<m { row[q] += factor * uRow[q] }
            }
            for q in 0..<m { product[rowOf[s]][positionOf[q]] = row[q] }
        }
        return product
    }
}

extension SparseLUTests {
    // MARK: LU-04.6

    /// The row's test: each of the 40 matrices of `randomSparseFamily()` is factored by
    /// `factorize` at the defaults of `NumericsConstants` and ends with m pivots; the product
    /// of the dense factors (`denseProduct()`) is B, every entry to 1e-10 times the largest
    /// magnitude of an entry of B, with B read from the problem (`basisMatrix`), not from
    /// the workspace; the fill ratio is finite and at least 1. With it: in the pivot order
    /// L is unit lower triangular and U upper triangular.
    ///
    /// "At least 1" is a property of this family, not of the type: an entry that cancels in
    /// an update is in B and not in the factors, and E7's second example has the ratio 6/7
    /// (`theFillRatioIsAtLeastOneAsRowsLU046AndLU073Say` of `SparseLUFindingTests`). No
    /// update of these 40 matrices cancels.
    @Test func theFactorsReconstructTheBasis() {
        let family = randomSparseFamily()
        #expect(family.count == 40 && family.first?.lp.m == 4 && family.last?.lp.m == 160, "40 matrices of order 4 to 160")
        var worstMiss = 0.0
        var worstLabel = "none"
        var smallestRatio = Double.infinity
        var largestRatio = -Double.infinity
        var withMultipliers = 0
        var withFill = 0
        for (label, _, lp, basic) in family {
            let m = lp.m
            let b = basisMatrix(basic, lp)
            var largest = 0.0
            for i in 0..<m {
                for p in 0..<m { largest = max(largest, abs(b[i, p])) }
            }
            var workspace = Workspace(basic: basic, lp: lp)
            let count = workspace.factorize(
                pivotThreshold: NumericsConstants.sparseLUPivotThreshold,
                dropTolerance: NumericsConstants.sparseLUDropTolerance,
                singularityTolerance: NumericsConstants.sparseLUSingularityTolerance)
            #expect(count == m, "\(label): \(count) pivots of \(m)")

            // The shape of the dense factors in the pivot order.
            let (l, u, rowOf, positionOf) = workspace.denseFactors()
            var shape: [String] = []
            if rowOf.sorted() != Array(0..<m) || positionOf.sorted() != Array(0..<m) { shape.append("the orders are no permutations") }
            if l.count != m || u.count != count || l.contains(where: { $0.count != count }) || u.contains(where: { $0.count != m }) {
                shape.append("L is not m × pivots or U not pivots × m")
            } else {
                for s in 0..<m {
                    for t in 0..<count {
                        if t > s && l[s][t] != 0 { shape.append("L[\(s)][\(t)] above the diagonal") }
                        if t == s && l[s][t] != 1 { shape.append("L[\(s)][\(s)] is \(l[s][t])") }
                    }
                }
                for t in 0..<count {
                    for q in 0..<min(t, m) where u[t][q] != 0 { shape.append("U[\(t)][\(q)] below the diagonal") }
                    if t < m && u[t][t] != workspace.pivots[t].value { shape.append("U[\(t)][\(t)] is not the pivot") }
                }
            }
            #expect(shape.isEmpty, "\(label): the dense factors in the pivot order, \(shape.count) faults: \(shape.prefix(3))")

            // The product against B, per entry, relative to the largest magnitude of B.
            let product = workspace.denseProduct()
            guard product.count == m, !product.contains(where: { $0.count != m }) else {
                Issue.record("\(label): the product is not m × m")
                continue
            }
            var miss = 0.0
            var missAt = (row: 0, position: 0)
            for i in 0..<m {
                for p in 0..<m {
                    let difference = abs(product[i][p] - b[i, p])
                    // A NaN is the largest miss and stays it.
                    if difference.isNaN || difference > miss {
                        miss = difference
                        missAt = (i, p)
                    }
                }
            }
            let relative = miss / largest
            #expect(
                miss <= 1e-10 * largest,
                "\(label): the product misses B by \(miss) at row \(missAt.row), position \(missAt.position): \(relative) of the largest entry \(largest)")
            if relative.isNaN || relative > worstMiss {
                worstMiss = relative
                worstLabel = label
            }

            #expect(workspace.fillRatio.isFinite, "\(label): fill ratio \(workspace.fillRatio)")
            #expect(workspace.fillRatio >= 1, "\(label): fill ratio \(workspace.fillRatio)")
            smallestRatio = min(smallestRatio, workspace.fillRatio)
            largestRatio = max(largestRatio, workspace.fillRatio)
            if workspace.lEtas.contains(where: { !$0.multipliers.isEmpty }) { withMultipliers += 1 }
            if workspace.fillRatio > 1 { withFill += 1 }
        }
        #expect(withMultipliers > 0, "no matrix of the family has a multiplier: every L is the identity")
        #expect(withFill > 0, "no matrix of the family fills")
        print(
            "LU-04.6 theFactorsReconstructTheBasis: largest relative miss \(worstMiss) (\(worstLabel)); "
                + "fill ratio from \(smallestRatio) to \(largestRatio); \(withMultipliers) of \(family.count) with multipliers, \(withFill) with fill")
    }
}

// MARK: - Group LU-05: the factors in solve order, `ftran`, `btran` (§5.3)

/// "The matrices of LU-04" of the rows of this group: the 40 bases of `randomSparseFamily()`
/// and the 36 of `mixedBasisCases()`.
private func matricesOfLU04() -> [(label: String, lp: CompiledLP, basic: [Int32])] {
    randomSparseFamily().map { ($0.label, $0.lp, $0.basic) } + mixedBasisCases().map { ($0.label, $0.lp, $0.basic) }
}

/// A problem whose matrix is `dense` (square), every column structural: with the basis
/// 0, 1, …, m − 1 the basis matrix is `dense` itself. A zero of `dense` is not stored.
private func basisProblem(of dense: [[Double]]) -> (lp: CompiledLP, basic: [Int32]) {
    let m = dense.count
    var entries: [(row: Int, col: Int, value: Double)] = []
    for i in 0..<m {
        for j in 0..<m where dense[i][j] != 0 { entries.append((i, j, dense[i][j])) }
    }
    let lp = CompiledLP(
        a: SparseCSC.fromTriplets(rows: m, cols: m, entries), c: [Double](repeating: 0, count: m),
        xl: [Double](repeating: 0, count: m), xu: [Double](repeating: inf, count: m),
        rl: [Double](repeating: 0, count: m), ru: [Double](repeating: 1, count: m))
    return (lp, (0..<m).map { Int32($0) })
}

/// What the factors a `SparseLU` keeps differ in from those of a workspace: pivot for pivot
/// in the order taken, entry for entry in the order stored, the values bit for bit.
private func factorDifferences(_ lu: SparseLU, _ workspace: Workspace) -> [String] {
    var found: [String] = []
    if lu.m != workspace.m { found.append("m") }
    if lu.pivots.map(\.row) != workspace.pivots.map(\.row) { found.append("pivot rows") }
    if lu.pivots.map(\.position) != workspace.pivots.map(\.position) { found.append("pivot positions") }
    if lu.pivots.map(\.value.bitPattern) != workspace.pivots.map(\.value.bitPattern) { found.append("pivot values") }
    if lu.etas.map(\.pivotRow) != workspace.lEtas.map(\.pivotRow) { found.append("eta pivot rows") }
    if lu.etas.map(\.rows) != workspace.lEtas.map(\.rows) { found.append("eta rows") }
    if lu.etas.map({ $0.multipliers.map(\.bitPattern) }) != workspace.lEtas.map({ $0.multipliers.map(\.bitPattern) }) {
        found.append("multipliers")
    }
    if lu.uRows.map({ $0.map(\.position) }) != workspace.uRows.map({ $0.map(\.position) }) { found.append("U positions") }
    if lu.uRows.map({ $0.map(\.value.bitPattern) }) != workspace.uRows.map({ $0.map(\.value.bitPattern) }) {
        found.append("U values")
    }
    if lu.fillRatio.bitPattern != workspace.fillRatio.bitPattern { found.append("fill ratio") }
    return found
}

/// The 4 × 4 example of the proofs (`verification/lean/SparseLUSolves.lean`, S5 (a)): B, and
/// its workspace eliminated by hand on the pivots (2, 1), (0, 3), (3, 0), (1, 2), so that
/// neither the rows (2, 0, 3, 1) nor the positions (1, 3, 0, 2) are in the identity order.
private func proofExample() -> (b: [[Double]], workspace: Workspace) {
    let b: [[Double]] = [[2, 2, 2, 2], [4, 4, -2, 1], [1, 2, 0, 1], [4, 0, 3, 1]]
    var workspace = handBuilt(b)
    for (row, position) in [(2, 1), (0, 3), (3, 0), (1, 2)] as [(Int32, Int32)] {
        workspace.eliminate(row: row, position: position)
    }
    return (b, workspace)
}

extension SparseLUTests {
    // MARK: LU-05.1

    /// The row's test: on the matrices of LU-04 the initializer keeps m pivots, and their
    /// rows and their positions are each a permutation of 0..<m. With it: "in pivot order"
    /// is the order `factorize` took them in at the defaults (pivot for pivot, eta for eta,
    /// U row for U row, bit for bit, with its fill ratio); the eta and the U row of a pivot
    /// are its own; and the shape the solves read: an eta names only rows pivoted later, a
    /// U row only its pivot's position and positions pivoted later.
    @Test func theInitializerKeepsMPivots() {
        let matrices = matricesOfLU04()
        #expect(matrices.count == 76)
        for (label, lp, basic) in matrices {
            let m = lp.m
            guard let lu = try? SparseLU(basic: basic, lp: lp) else {
                Issue.record("\(label): the initializer threw")
                continue
            }
            #expect(lu.m == m, "\(label): m")
            #expect(lu.pivots.count == m, "\(label): \(lu.pivots.count) pivots of \(m)")
            #expect(lu.pivots.map { Int($0.row) }.sorted() == Array(0..<m), "\(label): the rows are a permutation")
            #expect(lu.pivots.map { Int($0.position) }.sorted() == Array(0..<m), "\(label): the positions are a permutation")
            #expect(lu.etas.count == m && lu.uRows.count == m, "\(label): one eta and one U row for each pivot")
            var workspace = Workspace(basic: basic, lp: lp)
            _ = workspace.factorize(pivotThreshold: 0.1, dropTolerance: 1e-14, singularityTolerance: 1e-11)
            #expect(factorDifferences(lu, workspace) == [], "\(label): the factors of `factorize` at the defaults, in its order")
            #expect(lu.fillRatio.isFinite && lu.fillRatio > 0, "\(label): fill ratio \(lu.fillRatio)")
            var rowStep = [Int](repeating: -1, count: m)
            var positionStep = [Int](repeating: -1, count: m)
            for (t, pivot) in lu.pivots.enumerated() {
                rowStep[Int(pivot.row)] = t
                positionStep[Int(pivot.position)] = t
            }
            var misplaced = 0
            var early = 0
            for t in 0..<min(lu.pivots.count, lu.etas.count, lu.uRows.count) {
                let pivot = lu.pivots[t]
                if lu.etas[t].pivotRow != pivot.row { misplaced += 1 }
                if lu.uRows[t].filter({ $0.position == pivot.position }).map(\.value) != [pivot.value] { misplaced += 1 }
                for k in lu.etas[t].rows where rowStep[Int(k)] <= t { early += 1 }
                for entry in lu.uRows[t] where positionStep[Int(entry.position)] < t { early += 1 }
            }
            #expect(misplaced == 0, "\(label): \(misplaced) etas or U rows are not their pivot's")
            #expect(early == 0, "\(label): \(early) eta rows or U positions were pivoted before their step")
        }
    }

    /// The three arguments reach `factorize`, and their defaults are the row's 0.1, 1e-14
    /// and 1e-11 (the constants of LU-03, LU-04 and LU-02). Short of m pivots the
    /// initializer throws `NumericalError.singular` with the positions and the rows that are
    /// left (since LU-06.2; both lists were empty until then, and the test's name is of that
    /// time), whatever left it short: the matrix, the singularity tolerance or a drop.
    @Test func theInitializerPassesItsArgumentsOnAndThrowsAnEmptySingularWhenShort() {
        #expect(NumericsConstants.sparseLUPivotThreshold == 0.1)
        #expect(NumericsConstants.sparseLUDropTolerance == 1e-14)
        #expect(NumericsConstants.sparseLUSingularityTolerance == 1e-11)
        func reference(_ problem: (lp: CompiledLP, basic: [Int32]), _ threshold: Double, _ drop: Double, _ tolerance: Double) -> Workspace {
            var workspace = Workspace(basic: problem.basic, lp: problem.lp)
            _ = workspace.factorize(pivotThreshold: threshold, dropTolerance: drop, singularityTolerance: tolerance)
            return workspace
        }
        // The threshold: the corner of 0.9 beside a 10 (LU-03) is the first pivot only at 0.05.
        let pattern = basisProblem(of: thresholdPattern(corner: 0.9))
        let byDefault = try? SparseLU(basic: pattern.basic, lp: pattern.lp)
        let written = try? SparseLU(
            basic: pattern.basic, lp: pattern.lp, pivotThreshold: 0.1, dropTolerance: 1e-14, singularityTolerance: 1e-11)
        let low = try? SparseLU(basic: pattern.basic, lp: pattern.lp, pivotThreshold: 0.05)
        #expect(byDefault.map { factorDifferences($0, reference(pattern, 0.1, 1e-14, 1e-11)) } == [], "the defaults")
        #expect(written.map { factorDifferences($0, reference(pattern, 0.1, 1e-14, 1e-11)) } == [], "the defaults written out")
        #expect(low.map { factorDifferences($0, reference(pattern, 0.05, 1e-14, 1e-11)) } == [], "threshold 0.05")
        #expect(byDefault?.pivots.first.map { "\($0.row) \($0.position)" } == "0 1")
        #expect(low?.pivots.first.map { "\($0.row) \($0.position)" } == "0 0")
        // The drop tolerance: 1.25 − 1 · 1 = 0.25 is dropped at 0.5 and kept at 0.25.
        let square = basisProblem(of: [[4, 1], [4, 1.25]])
        #expect(throws: NumericalError.singular(positions: [1], rows: [1])) {
            _ = try SparseLU(basic: square.basic, lp: square.lp, dropTolerance: 0.5)
        }
        let kept = try? SparseLU(basic: square.basic, lp: square.lp, dropTolerance: 0.25)
        #expect(kept.map { factorDifferences($0, reference(square, 0.1, 0.25, 1e-11)) } == [], "drop tolerance 0.25")
        // The singularity tolerance: the singleton 0.25 is refused at 0.5 and taken at 0.25.
        let diagonal = basisProblem(of: [[1, 0], [0, 0.25]])
        #expect(throws: NumericalError.singular(positions: [1], rows: [1])) {
            _ = try SparseLU(basic: diagonal.basic, lp: diagonal.lp, singularityTolerance: 0.5)
        }
        let taken = try? SparseLU(basic: diagonal.basic, lp: diagonal.lp, singularityTolerance: 0.25)
        #expect(taken?.pivots.count == 2, "singularity tolerance 0.25")
        // Singular by the matrix: a column named twice; the repeated column and the zero
        // column of the proofs (S6 (b)).
        let lp = matrixLP(rows: 12, density: 0.5, seed: 5)
        var twice = (0..<12).map { Int32($0) }
        twice[7] = 3
        let named = thrownReport(basic: twice, lp: lp)
        #expect(named?.positions.count == 1 && named?.rows.count == 1, "a column named twice: \(String(describing: named))")
        #expect([3, 7].contains(named?.positions.first ?? -1), "a column named twice: \(String(describing: named))")
        let repeated = basisProblem(of: [[1, 0, 1], [2, 1, 2], [0, 1, 0]])
        #expect(throws: NumericalError.singular(positions: [2], rows: [0])) {
            _ = try SparseLU(basic: repeated.basic, lp: repeated.lp)
        }
        let zeroColumn = basisProblem(of: [[1, 0, 2], [3, 0, 7], [5, 0, 12]])
        #expect(throws: NumericalError.singular(positions: [1], rows: [1])) {
            _ = try SparseLU(basic: zeroColumn.basic, lp: zeroColumn.lp)
        }
    }

    /// `init(factors:)` takes the factors of a workspace as they stand, in its pivot order,
    /// and does not judge them: the seam between the elimination and the solves, and what
    /// the tests of the solves build the example of the proofs with. The example's factors
    /// are the ones the Lean file writes out (S5 (a)).
    @Test func theFactorsOfAWorkspaceAreKeptAsTheyStand() {
        let (_, workspace) = proofExample()
        let lu = SparseLU(factors: workspace)
        #expect(lu.m == 4)
        #expect(lu.pivots.map(\.row) == [2, 0, 3, 1])
        #expect(lu.pivots.map(\.position) == [1, 3, 0, 2])
        #expect(lu.pivots.map(\.value) == [2, 1, 3, -1])
        #expect(lu.etas.map(\.pivotRow) == [2, 0, 3, 1])
        #expect(lu.etas.map(\.rows) == [[0, 1], [1, 3], [1], []])
        #expect(lu.etas.map(\.multipliers) == [[1, 2], [-1, 1], [1], []])
        #expect(lu.uRows.map { $0.map(\.position) } == [[0, 1, 3], [0, 2, 3], [0, 2], [2]])
        #expect(lu.uRows.map { $0.map(\.value) } == [[1, 2, 1], [1, 2, 1], [3, 1], [-1]])
        #expect(factorDifferences(lu, workspace) == [])
        // Short of m pivots (the repeated column of S6 (b): 2 of 3) it keeps what there is.
        var short = handBuilt([[1, 0, 1], [2, 1, 2], [0, 1, 0]])
        let count = short.factorize(pivotThreshold: 0.1, dropTolerance: 1e-14, singularityTolerance: 1e-11)
        let kept = SparseLU(factors: short)
        #expect(count == 2 && kept.pivots.count == 2 && kept.etas.count == 2 && kept.uRows.count == 2)
        #expect(factorDifferences(kept, short) == [])
        // The order alone, as LU-01 built it: no pivot.
        let none = SparseLU(m: 3)
        #expect(none.m == 3 && none.pivots.isEmpty && none.etas.isEmpty && none.uRows.isEmpty && none.fillRatio == 1)
    }
}

/// The dense L of `denseFactors()` times y, both given by row: entry i of the result is row
/// i of L·y. L is unit lower triangular in the pivot order, so y goes into that order and
/// the product comes back from it. For tests.
private func denseLTimes(_ workspace: Workspace, _ y: [Double]) -> [Double] {
    let (l, _, rowOf, _) = workspace.denseFactors()
    var product = [Double](repeating: 0, count: workspace.m)
    for s in 0..<l.count {
        var sum = 0.0
        for t in 0..<l[s].count { sum += l[s][t] * y[rowOf[t]] }
        product[rowOf[s]] = sum
    }
    return product
}

extension SparseLUTests {
    // MARK: LU-05.2

    /// The row's test: on the 4 × 4 example of the proofs (S5 (a): pivot rows 2, 0, 3, 1)
    /// the dense L times the result of the L part gives the right-hand side back to 1e-14.
    /// The right-hand sides are whole numbers, so every step is exact; the proofs' own
    /// (1, 2, 3, 4) is also written out by hand.
    @Test func theLPartInvertsL() {
        let (_, workspace) = proofExample()
        let lu = SparseLU(factors: workspace)
        var byHand: [Double] = [1, 2, 3, 4]
        lu.solveL(&byHand)
        #expect(byHand == [-2, -12, 3, 6])
        var rng = SeededGenerator(seed: 5201)
        var rightHandSides: [[Double]] = [[1, 2, 3, 4], [1, 0, 0, 0], [0, 1, 0, 0], [0, 0, 1, 0], [0, 0, 0, 1]]
        for _ in 0..<5 { rightHandSides.append((0..<4).map { _ in Double(rng.integer(in: -9...9)) }) }
        for b in rightHandSides {
            var y = b
            lu.solveL(&y)
            #expect(y.count == 4 && maxDifference(denseLTimes(workspace, y), b) <= 1e-14, "L times the result of \(b)")
        }
    }

    /// The same on the matrices of LU-04, in the pivot orders `factorize` takes (the proofs
    /// have the general order only on the example): L times the result is the right-hand
    /// side, to 1e-10 of its largest entry, for a dense one and for a unit vector.
    @Test func theLPartInvertsLOnTheMatricesOfLU04() {
        var rng = SeededGenerator(seed: 5202)
        var worst = 0.0
        var withMultipliers = 0
        for (label, lp, basic) in matricesOfLU04() {
            let m = lp.m
            var workspace = Workspace(basic: basic, lp: lp)
            _ = workspace.factorize(pivotThreshold: 0.1, dropTolerance: 1e-14, singularityTolerance: 1e-11)
            let lu = SparseLU(factors: workspace)
            if lu.etas.contains(where: { !$0.multipliers.isEmpty }) { withMultipliers += 1 }
            var unit = [Double](repeating: 0, count: m)
            unit[rng.integer(in: 0...(m - 1))] = 1
            for b in [randomVector(m, &rng, in: -5...5), unit] {
                var y = b
                lu.solveL(&y)
                let miss = maxDifference(denseLTimes(workspace, y), b) / Vec.maxAbs(b)
                #expect(
                    y.allSatisfy(\.isFinite) && miss <= 1e-10,
                    "\(label): L times the result misses the right-hand side by \(miss) of its largest entry")
                if miss > worst { worst = miss }
            }
        }
        #expect(withMultipliers > 0, "no matrix has a multiplier: every L is the identity")
        print("LU-05.2 theLPartInvertsLOnTheMatricesOfLU04: largest relative miss \(worst); \(withMultipliers) of 76 with multipliers")
    }

    /// Zeros, values that are not finite, and the order inside an eta. No eta is passed
    /// over for a zero `y[i_t]`: the eta of the example's second step (row 0, a zero) turns
    /// the −0 of row 1 into −0 − (−1 · 0) = +0, which passing over it would not. A NaN
    /// reaches the rows the etas carry it to and no other; an infinity traps nothing. Every
    /// row of an eta is written once, so reversing every eta changes no bit of the result.
    @Test func theLPartOnZerosOnWhatIsNotFiniteAndTheOrderInsideAnEta() {
        let (_, workspace) = proofExample()
        let lu = SparseLU(factors: workspace)
        var zeros: [Double] = [0, -0.0, 0, 0]
        lu.solveL(&zeros)
        #expect(zeros == [0, 0, 0, 0])
        #expect(zeros.map(\.sign) == [.plus, .plus, .plus, .plus])
        var notANumber: [Double] = [.nan, 0, 0, 0]
        lu.solveL(&notANumber)
        #expect(notANumber.map(\.isNaN) == [true, true, false, true] && notANumber[2] == 0)
        var infinite: [Double] = [0, 0, .infinity, 0]
        lu.solveL(&infinite)
        #expect(infinite == [-.infinity, -.infinity, .infinity, .infinity])

        var rng = SeededGenerator(seed: 5203)
        var compared = 0
        for (label, lp, basic) in matricesOfLU04() {
            var factored = Workspace(basic: basic, lp: lp)
            _ = factored.factorize(pivotThreshold: 0.1, dropTolerance: 1e-14, singularityTolerance: 1e-11)
            guard factored.lEtas.contains(where: { $0.rows.count > 1 }) else { continue }
            var reversed = factored
            for t in reversed.lEtas.indices {
                reversed.lEtas[t].rows.reverse()
                reversed.lEtas[t].multipliers.reverse()
            }
            let b = randomVector(lp.m, &rng, in: -5...5)
            var first = b
            var second = b
            SparseLU(factors: factored).solveL(&first)
            SparseLU(factors: reversed).solveL(&second)
            #expect(first != b, "\(label): the L part changed nothing")
            #expect(first.map(\.bitPattern) == second.map(\.bitPattern), "\(label): the result with every eta reversed")
            compared += 1
        }
        #expect(compared > 0, "no matrix has an eta of two rows")
    }
}

extension SparseLUTests {
    // MARK: LU-05.3

    /// The row's test: `ftran` against `denseSolve` on the basis matrix, for the matrices of
    /// LU-04 (two dense right-hand sides and a unit vector each): every entry within 1e-8
    /// of the largest magnitude of the reference solution. A NaN is no small difference:
    /// the result has to be finite. With it, B·x against the right-hand side.
    @Test func ftranMatchesDenseSolve() {
        var rng = SeededGenerator(seed: 5301)
        var worst = 0.0
        var worstLabel = "none"
        var worstResidual = 0.0
        var solved = 0
        for (label, lp, basic) in matricesOfLU04() {
            let m = lp.m
            let b = basisMatrix(basic, lp)
            guard let lu = try? SparseLU(basic: basic, lp: lp) else {
                Issue.record("\(label): the initializer threw")
                continue
            }
            var unit = [Double](repeating: 0, count: m)
            unit[rng.integer(in: 0...(m - 1))] = 1
            for rhs in [randomVector(m, &rng, in: -5...5), randomVector(m, &rng, in: -5...5), unit] {
                guard let reference = denseSolve(b, rhs) else {
                    Issue.record("\(label): the reference solve failed")
                    continue
                }
                var x = rhs
                lu.ftran(&x)
                guard x.count == m, x.allSatisfy(\.isFinite) else {
                    Issue.record("\(label): the result of ftran has \(x.count) entries of \(m), or one that is not finite")
                    continue
                }
                let miss = maxDifference(x, reference) / Vec.maxAbs(reference)
                #expect(miss <= 1e-8, "\(label): ftran misses the dense solve by \(miss) of the solution's largest entry")
                if miss > worst {
                    worst = miss
                    worstLabel = label
                }
                worstResidual = max(worstResidual, residual(b, x, rhs) / Vec.maxAbs(rhs))
                solved += 1
            }
        }
        #expect(solved == 228, "\(solved) of 228 solves compared")
        #expect(worstResidual <= 1e-10, "B·x misses the right-hand side by \(worstResidual) of its largest entry")
        print("LU-05.3 ftranMatchesDenseSolve: largest relative miss \(worst) (\(worstLabel)); largest residual \(worstResidual)")
    }

    /// The 4 × 4 example of the proofs (S5 (a)) in its own pivot order, rows 2, 0, 3, 1 and
    /// positions 1, 3, 0, 2: the right-hand side (1, 2, 3, 4), given by row, becomes
    /// (−2, 29/2, 12, −24), given by basis position, exactly, and B·x is the right-hand
    /// side. The same basis through the initializer, in whatever order it takes.
    @Test func ftranSolvesTheExampleOfTheProofs() {
        let (b, workspace) = proofExample()
        var x: [Double] = [1, 2, 3, 4]
        SparseLU(factors: workspace).ftran(&x)
        #expect(x == [-2, 14.5, 12, -24])
        let product = (0..<4).map { i in (0..<4).reduce(0.0) { $0 + b[i][$1] * x[$1] } }
        #expect(product == [1, 2, 3, 4])
        let problem = basisProblem(of: b)
        var again: [Double] = [1, 2, 3, 4]
        (try? SparseLU(basic: problem.basic, lp: problem.lp))?.ftran(&again)
        #expect(again.count == 4 && maxDifference(again, [-2, 14.5, 12, -24]) <= 1e-12)
    }

    /// "A zero pivot value is skipped" (§5.3): the step divides nothing and the position
    /// keeps 0. That guards the division; it does not solve (S8 (a) of the proofs: L = I,
    /// U = [[1, 1], [0, 0]], b = (1, 1) gives (1, 0), and no x solves). The value read is
    /// `pivots[t].value`: the row's own entry in the pivot's position is passed over. After
    /// `init(basic:lp:…)` no pivot is zero, so only factors written by hand reach the skip.
    @Test func aZeroPivotIsSkippedByFtran() {
        var written = Workspace(m: 2)
        written.pivots = [Workspace.Pivot(row: 0, position: 0, value: 1), Workspace.Pivot(row: 1, position: 1, value: 0)]
        written.lEtas = [
            Workspace.Eta(pivotRow: 0, rows: [], multipliers: []), Workspace.Eta(pivotRow: 1, rows: [], multipliers: []),
        ]
        written.uRows = [
            [Workspace.Entry(position: 0, value: 1), Workspace.Entry(position: 1, value: 1)],
            [Workspace.Entry(position: 1, value: 0)],
        ]
        var x: [Double] = [1, 1]
        SparseLU(factors: written).ftran(&x)
        #expect(x == [1, 0])
        // The example of the proofs with the pivot of its second step (row 0, position 3)
        // set to zero: position 3 keeps 0 and the other three follow from it.
        for zero in [0.0, -0.0] {
            var (_, workspace) = proofExample()
            workspace.pivots[1].value = zero
            var x: [Double] = [1, 2, 3, 4]
            SparseLU(factors: workspace).ftran(&x)
            #expect(x == [-2, 2.5, 12, 0], "pivot \(zero)")
        }
        // The pivot value is the pivot's: a row whose own entry there differs changes nothing.
        var (_, other) = proofExample()
        other.uRows[1][2].value = 99
        var same: [Double] = [1, 2, 3, 4]
        SparseLU(factors: other).ftran(&same)
        #expect(same == [-2, 14.5, 12, -24])
        // Through the initializer no pivot value is zero or not finite.
        for (label, lp, basic) in matricesOfLU04() {
            let unusable = (try? SparseLU(basic: basic, lp: lp))?.pivots.filter { $0.value == 0 || !$0.value.isFinite }.count
            #expect(unusable == 0, "\(label): \(String(describing: unusable)) pivot values are zero or not finite")
        }
    }

    /// Right-hand sides that are not ordinary, and the order of storage. Zeros give zeros;
    /// a NaN or an infinity traps nothing and is not hidden. The sum over a U row runs in
    /// the order the row is stored, so that order can reach the last bits of the result
    /// and nothing more; the order inside an eta reaches nothing (LU-05.2).
    @Test func ftranOnZerosOnWhatIsNotFiniteAndTheOrderOfStorage() {
        let (_, workspace) = proofExample()
        let lu = SparseLU(factors: workspace)
        var zeros: [Double] = [0, 0, 0, 0]
        lu.ftran(&zeros)
        #expect(zeros == [0, 0, 0, 0])
        var notANumber: [Double] = [.nan, 0, 0, 0]
        lu.ftran(&notANumber)
        #expect(notANumber.count == 4 && notANumber.allSatisfy(\.isNaN))
        var infinite: [Double] = [0, 0, .infinity, 0]
        lu.ftran(&infinite)
        #expect(infinite.count == 4 && infinite[2] == .infinity && infinite[0].isNaN && infinite[1].isNaN && infinite[3].isNaN)

        var rng = SeededGenerator(seed: 5303)
        var compared = 0
        var differing = 0
        var widest = 0.0
        for (label, lp, basic) in matricesOfLU04() {
            var factored = Workspace(basic: basic, lp: lp)
            _ = factored.factorize(pivotThreshold: 0.1, dropTolerance: 1e-14, singularityTolerance: 1e-11)
            var reversed = factored
            for t in reversed.uRows.indices { reversed.uRows[t].reverse() }
            for t in reversed.lEtas.indices {
                reversed.lEtas[t].rows.reverse()
                reversed.lEtas[t].multipliers.reverse()
            }
            let rhs = randomVector(lp.m, &rng, in: -5...5)
            var first = rhs
            var second = rhs
            SparseLU(factors: factored).ftran(&first)
            SparseLU(factors: reversed).ftran(&second)
            #expect(first != rhs, "\(label): ftran changed nothing")
            let apart = maxDifference(first, second) / Vec.maxAbs(first)
            #expect(
                first.allSatisfy(\.isFinite) && second.allSatisfy(\.isFinite) && apart <= 1e-12,
                "\(label): every U row and eta reversed moves the result by \(apart) of its largest entry")
            compared += 1
            if first.map(\.bitPattern) != second.map(\.bitPattern) { differing += 1 }
            widest = max(widest, apart)
        }
        print("LU-05.3 the order of storage: \(differing) of \(compared) results differ in a bit with every U row and eta reversed; largest relative difference \(widest)")
    }

    /// A right-hand side whose length is not m stops the process, as `DenseLU.solve` does
    /// (a precondition; nothing is thrown). One entry too many would otherwise be read as m.
    @Test func aRightHandSideOfTheWrongLengthStopsFtran() async {
        await #expect(processExitsWith: .failure) {
            let (_, workspace) = proofExample()
            var long: [Double] = [1, 2, 3, 4, 5]
            SparseLU(factors: workspace).ftran(&long)
        }
    }
}

/// The transpose of the dense U of `denseFactors()` times v: v is given by row (entry i is
/// the value of the pivot whose row is i) and the result by basis position. For tests.
private func denseUTransposeTimes(_ workspace: Workspace, _ v: [Double]) -> [Double] {
    let (_, u, rowOf, positionOf) = workspace.denseFactors()
    var product = [Double](repeating: 0, count: workspace.m)
    for q in 0..<workspace.m {
        var sum = 0.0
        for t in 0..<u.count { sum += u[t][q] * v[rowOf[t]] }
        product[positionOf[q]] = sum
    }
    return product
}

extension SparseLUTests {
    // MARK: LU-05.4

    /// The row's test: on the 4 × 4 example of the proofs (S5 (a): positions 1, 3, 0, 2) the
    /// transpose of the dense U times the result of the Uᵀ part gives the right-hand side
    /// back to 1e-14. The proofs' own c = (1, −1, 2, 0), given by position, is written out
    /// by hand: v = (1/2, −2/3, −1/2, 1/3) by row. And what the part keeps where: v_t by row
    /// in the vector it returns, and in `c[j_t]` the value that v_t was divided from.
    @Test func theUTransposePartInvertsUTranspose() {
        let (_, workspace) = proofExample()
        let lu = SparseLU(factors: workspace)
        var byHand: [Double] = [1, -1, 2, 0]
        let v = lu.solveUTranspose(&byHand)
        #expect(v.count == 4 && maxDifference(v, [0.5, -2.0 / 3, -0.5, 1.0 / 3]) <= 1e-14)
        #expect(maxDifference(byHand, [1, -1, 2.0 / 3, 0.5]) <= 1e-14)
        for c in [[1, -1, 2, 0], [1, 0, 0, 0], [0, 1, 0, 0], [0, 0, 1, 0], [0, 0, 0, 1]] as [[Double]] {
            var reduced = c
            let v = lu.solveUTranspose(&reduced)
            guard v.count == 4 else {
                Issue.record("\(v.count) entries of 4")
                continue
            }
            #expect(maxDifference(denseUTransposeTimes(workspace, v), c) <= 1e-14, "Uᵀ times the result of \(c)")
            let elsewhere = lu.pivots.filter { reduced[Int($0.position)] / $0.value != v[Int($0.row)] }.count
            #expect(elsewhere == 0, "\(c): \(elsewhere) pivots whose c[j_t] / u_t is not the v_t returned")
        }
    }

    /// The same on the matrices of LU-04, in the pivot orders `factorize` takes: Uᵀ times
    /// the result is the right-hand side, to 1e-10 of its largest entry, for a dense one
    /// and for a unit vector.
    @Test func theUTransposePartInvertsUTransposeOnTheMatricesOfLU04() {
        var rng = SeededGenerator(seed: 5401)
        var worst = 0.0
        for (label, lp, basic) in matricesOfLU04() {
            let m = lp.m
            var workspace = Workspace(basic: basic, lp: lp)
            _ = workspace.factorize(pivotThreshold: 0.1, dropTolerance: 1e-14, singularityTolerance: 1e-11)
            let lu = SparseLU(factors: workspace)
            var unit = [Double](repeating: 0, count: m)
            unit[rng.integer(in: 0...(m - 1))] = 1
            for c in [randomVector(m, &rng, in: -5...5), unit] {
                var reduced = c
                let v = lu.solveUTranspose(&reduced)
                guard v.count == m, v.allSatisfy(\.isFinite) else {
                    Issue.record("\(label): the result has \(v.count) entries of \(m), or one that is not finite")
                    continue
                }
                let miss = maxDifference(denseUTransposeTimes(workspace, v), c) / Vec.maxAbs(c)
                #expect(miss <= 1e-10, "\(label): Uᵀ times the result misses the right-hand side by \(miss) of its largest entry")
                if miss > worst { worst = miss }
            }
        }
        print("LU-05.4 theUTransposePartInvertsUTransposeOnTheMatricesOfLU04: largest relative miss \(worst)")
    }

    /// A zero pivot, values that are not finite, and the order inside a U row. A pivot
    /// value of zero is skipped: its v_t stays 0 and its row takes nothing from c (the
    /// example with the pivot of its second step set to zero). A NaN spreads along the
    /// rows and an infinity traps nothing. Every position of a U row is written once, so
    /// reversing every U row changes no bit of v or of what is left in c.
    @Test func theUTransposePartSkipsAZeroPivotAndIgnoresTheOrderInsideAURow() {
        var (_, withZero) = proofExample()
        withZero.pivots[1].value = 0
        var c: [Double] = [1, -1, 2, 0]
        let v = SparseLU(factors: withZero).solveUTranspose(&c)
        #expect(v == [0, -1.5, -0.5, 0.5])
        #expect(c == [1.5, -1, 1.5, 0.5])
        let lu = SparseLU(factors: proofExample().workspace)
        var notANumber: [Double] = [0, .nan, 0, 0]
        let spread = lu.solveUTranspose(&notANumber)
        #expect(spread.count == 4 && spread.allSatisfy(\.isNaN))
        var infinite: [Double] = [0, 0, .infinity, 0]
        #expect(lu.solveUTranspose(&infinite) == [0, -.infinity, 0, 0])

        var rng = SeededGenerator(seed: 5403)
        var compared = 0
        for (label, lp, basic) in matricesOfLU04() {
            var factored = Workspace(basic: basic, lp: lp)
            _ = factored.factorize(pivotThreshold: 0.1, dropTolerance: 1e-14, singularityTolerance: 1e-11)
            guard factored.uRows.contains(where: { $0.count > 2 }) else { continue }
            var reversed = factored
            for t in reversed.uRows.indices { reversed.uRows[t].reverse() }
            let c = randomVector(lp.m, &rng, in: -5...5)
            var first = c
            var second = c
            let v = SparseLU(factors: factored).solveUTranspose(&first)
            let w = SparseLU(factors: reversed).solveUTranspose(&second)
            #expect(v.contains { $0 != 0 }, "\(label): the Uᵀ part returned zeros")
            #expect(
                v.map(\.bitPattern) == w.map(\.bitPattern) && first.map(\.bitPattern) == second.map(\.bitPattern),
                "\(label): the result with every U row reversed")
            compared += 1
        }
        #expect(compared > 0, "no matrix has a U row of three entries")
    }
}

extension SparseLUTests {
    // MARK: LU-05.5

    /// The row's test: `btran` against `denseSolve` on the transpose of the basis matrix,
    /// for the matrices of LU-04 (two dense right-hand sides and a unit vector each): every
    /// entry within 1e-8 of the largest magnitude of the reference solution, the result
    /// finite. With it, Bᵀ·w against the right-hand side.
    @Test func btranMatchesDenseSolveOnTheTranspose() {
        var rng = SeededGenerator(seed: 5501)
        var worst = 0.0
        var worstLabel = "none"
        var worstResidual = 0.0
        var solved = 0
        for (label, lp, basic) in matricesOfLU04() {
            let m = lp.m
            let transpose = basisMatrix(basic, lp).transposed()
            guard let lu = try? SparseLU(basic: basic, lp: lp) else {
                Issue.record("\(label): the initializer threw")
                continue
            }
            var unit = [Double](repeating: 0, count: m)
            unit[rng.integer(in: 0...(m - 1))] = 1
            for rhs in [randomVector(m, &rng, in: -5...5), randomVector(m, &rng, in: -5...5), unit] {
                guard let reference = denseSolve(transpose, rhs) else {
                    Issue.record("\(label): the reference solve failed")
                    continue
                }
                var w = rhs
                lu.btran(&w)
                guard w.count == m, w.allSatisfy(\.isFinite) else {
                    Issue.record("\(label): the result of btran has \(w.count) entries of \(m), or one that is not finite")
                    continue
                }
                let miss = maxDifference(w, reference) / Vec.maxAbs(reference)
                #expect(miss <= 1e-8, "\(label): btran misses the dense solve by \(miss) of the solution's largest entry")
                if miss > worst {
                    worst = miss
                    worstLabel = label
                }
                worstResidual = max(worstResidual, residual(transpose, w, rhs) / Vec.maxAbs(rhs))
                solved += 1
            }
        }
        #expect(solved == 228, "\(solved) of 228 solves compared")
        #expect(worstResidual <= 1e-10, "Bᵀ·w misses the right-hand side by \(worstResidual) of its largest entry")
        print("LU-05.5 btranMatchesDenseSolveOnTheTranspose: largest relative miss \(worst) (\(worstLabel)); largest residual \(worstResidual)")
    }

    /// The 4 × 4 example of the proofs (S5 (a)) in its own pivot order: c = (1, −1, 2, 0),
    /// given by basis position, becomes w = (−7/6, −2/3, 2, 1), given by row, to 1e-14, and
    /// Bᵀ·w is c. The same basis through the initializer, in whatever order it takes.
    @Test func btranSolvesTheExampleOfTheProofs() {
        let (b, workspace) = proofExample()
        let expected: [Double] = [-7.0 / 6, -2.0 / 3, 2, 1]
        var w: [Double] = [1, -1, 2, 0]
        SparseLU(factors: workspace).btran(&w)
        #expect(w.count == 4 && maxDifference(w, expected) <= 1e-14)
        let product = (0..<4).map { p in (0..<4).reduce(0.0) { $0 + b[$1][p] * w[$1] } }
        #expect(maxDifference(product, [1, -1, 2, 0]) <= 1e-14)
        let problem = basisProblem(of: b)
        var again: [Double] = [1, -1, 2, 0]
        (try? SparseLU(basic: problem.basic, lp: problem.lp))?.btran(&again)
        #expect(again.count == 4 && maxDifference(again, expected) <= 1e-12)
    }

    /// A zero pivot, right-hand sides that are not ordinary, and the order of storage. The
    /// zero pivot is the Uᵀ part's to skip (LU-05.4); the second loop runs over every eta.
    /// Zeros give zeros; a NaN or an infinity traps nothing and is not hidden. The sum over
    /// an eta runs in the order the eta is stored, so that order can reach the last bits of
    /// the result and nothing more; the order inside a U row reaches nothing.
    @Test func btranSkipsAZeroPivotAndFollowsTheOrderOfStorageOnlyInItsRounding() {
        var (_, withZero) = proofExample()
        withZero.pivots[1].value = 0
        var skipped: [Double] = [1, -1, 2, 0]
        SparseLU(factors: withZero).btran(&skipped)
        #expect(skipped == [-3.5, -1.5, 6, 2])
        let lu = SparseLU(factors: proofExample().workspace)
        var zeros: [Double] = [0, 0, 0, 0]
        lu.btran(&zeros)
        #expect(zeros == [0, 0, 0, 0])
        var notANumber: [Double] = [0, .nan, 0, 0]
        lu.btran(&notANumber)
        #expect(notANumber.count == 4 && notANumber.allSatisfy(\.isNaN))
        var infinite: [Double] = [0, 0, .infinity, 0]
        lu.btran(&infinite)
        #expect(infinite == [-.infinity, -.infinity, .infinity, .infinity])

        var rng = SeededGenerator(seed: 5503)
        var compared = 0
        var differing = 0
        var widest = 0.0
        for (label, lp, basic) in matricesOfLU04() {
            var factored = Workspace(basic: basic, lp: lp)
            _ = factored.factorize(pivotThreshold: 0.1, dropTolerance: 1e-14, singularityTolerance: 1e-11)
            var reversed = factored
            for t in reversed.uRows.indices { reversed.uRows[t].reverse() }
            for t in reversed.lEtas.indices {
                reversed.lEtas[t].rows.reverse()
                reversed.lEtas[t].multipliers.reverse()
            }
            let rhs = randomVector(lp.m, &rng, in: -5...5)
            var first = rhs
            var second = rhs
            SparseLU(factors: factored).btran(&first)
            SparseLU(factors: reversed).btran(&second)
            #expect(first != rhs, "\(label): btran changed nothing")
            let apart = maxDifference(first, second) / Vec.maxAbs(first)
            #expect(
                first.allSatisfy(\.isFinite) && second.allSatisfy(\.isFinite) && apart <= 1e-12,
                "\(label): every U row and eta reversed moves the result by \(apart) of its largest entry")
            compared += 1
            if first.map(\.bitPattern) != second.map(\.bitPattern) { differing += 1 }
            widest = max(widest, apart)
        }
        print("LU-05.5 the order of storage: \(differing) of \(compared) results differ in a bit with every U row and eta reversed; largest relative difference \(widest)")
    }

    /// The two solves are each other's transpose: cᵀ·(B⁻¹·b) = (B⁻ᵀ·c)ᵀ·b. A check of both
    /// that asks no reference solve: `ftran`'s x by position against c by position, and
    /// `btran`'s w by row against b by row.
    @Test func theTwoSolvesAreAdjoint() {
        var rng = SeededGenerator(seed: 5504)
        var widest = 0.0
        for (label, lp, basic) in matricesOfLU04() {
            guard let lu = try? SparseLU(basic: basic, lp: lp) else {
                Issue.record("\(label): the initializer threw")
                continue
            }
            let b = randomVector(lp.m, &rng, in: -5...5)
            let c = randomVector(lp.m, &rng, in: -5...5)
            var x = b
            lu.ftran(&x)
            var w = c
            lu.btran(&w)
            let left = zip(c, x).reduce(0.0) { $0 + $1.0 * $1.1 }
            let right = zip(w, b).reduce(0.0) { $0 + $1.0 * $1.1 }
            let scale = zip(c, x).reduce(0.0) { $0 + abs($1.0 * $1.1) }
            let apart = abs(left - right) / scale
            #expect(apart <= 1e-10, "\(label): cᵀ·ftran(b) and btran(c)ᵀ·b are \(apart) apart, of the sum of the magnitudes")
            if apart > widest { widest = apart }
        }
        print("LU-05.5 theTwoSolvesAreAdjoint: largest relative difference \(widest)")
    }

    /// A right-hand side whose length is not m stops the process, as for `ftran`.
    @Test func aRightHandSideOfTheWrongLengthStopsBtran() async {
        await #expect(processExitsWith: .failure) {
            let (_, workspace) = proofExample()
            var long: [Double] = [1, 2, 3, 4, 5]
            SparseLU(factors: workspace).btran(&long)
        }
    }
}

// MARK: - LU-05.6: the all-logical basis and the empty basis

/// A problem with m rows and m + 3 structural columns, each with entries in up to three rows
/// (one entry is 1e30 when there is a row), for a basis made of logical columns alone: none
/// of these columns is in such a basis, and none may reach its factors.
private func problemBesideALogicalBasis(rows m: Int) -> CompiledLP {
    let n = m + 3
    var entries: [(row: Int, col: Int, value: Double)] = []
    for j in 0..<n {
        for k in 0..<min(m, 3) { entries.append(((j + k) % m, j, Double(j + 1) * (k % 2 == 0 ? 1.5 : -0.25))) }
    }
    if m > 0 { entries.append((0, 0, 1e30)) }
    return CompiledLP(
        a: SparseCSC.fromTriplets(rows: m, cols: n, entries), c: [Double](repeating: 1, count: n),
        xl: [Double](repeating: 0, count: n), xu: [Double](repeating: .infinity, count: n),
        rl: [Double](repeating: 0, count: m), ru: [Double](repeating: 1, count: m))
}

/// The orders of the basis positions that LU-05.6 runs for an order m ≥ 1: `rowOf[p]` is the
/// row whose logical stands in position p. The identity, the reversal, the shift by one
/// (not its own inverse from m = 3 on) and three seeded shuffles.
private func positionOrders(_ m: Int) -> [(label: String, rowOf: [Int])] {
    var orders: [(label: String, rowOf: [Int])] = [
        ("identity", Array(0..<m)),
        ("reversed", Array((0..<m).reversed())),
        ("shifted", (0..<m).map { ($0 + 1) % m }),
    ]
    for seed in [5601, 5602, 5603] as [UInt64] {
        var rng = SeededGenerator(seed: seed &+ UInt64(m))
        orders.append(("shuffle \(seed)", Array(0..<m).shuffled(using: &rng)))
    }
    return orders
}

/// The right-hand sides of LU-05.6 for an order m: fifteen special values turned through
/// every place (a zero of each sign, the largest finite double and its negative, the
/// smallest subnormal and its negative, another subnormal, the smallest normal number,
/// ordinary numbers and numbers near both ends of the range), then two vectors of seeded
/// entries of mixed size (binary exponents from −900 to 900).
private func exactRightHandSides(_ m: Int, seed: UInt64) -> [[Double]] {
    let special: [Double] = [
        0.0, -0.0, Double.greatestFiniteMagnitude, -Double.greatestFiniteMagnitude, Double.leastNonzeroMagnitude,
        -Double.leastNonzeroMagnitude, 0x1p-1060, Double.leastNormalMagnitude, 1, -3.5, 0.1, -1e17, 1e-300, 1e300,
        Double.ulpOfOne,
    ]
    var vectors = special.indices.map { shift in (0..<m).map { special[($0 + shift) % special.count] } }
    var rng = SeededGenerator(seed: seed)
    for _ in 0..<2 {
        vectors.append(
            (0..<m).map { _ in
                let scale = Double(sign: .plus, exponent: Int.random(in: -900...900, using: &rng), significand: 1)
                return Double.random(in: -1...1, using: &rng) * scale
            })
    }
    return vectors
}

/// The first place where `got` is not `expected` bit for bit, as text; nil when they agree.
private func firstBitDifference(_ got: [Double], _ expected: [UInt64]) -> String? {
    if got.count != expected.count { return "\(got.count) entries, not \(expected.count)" }
    for (k, value) in got.enumerated() where value.bitPattern != expected[k] {
        let wanted = Double(bitPattern: expected[k])
        return "at \(k): \(value) (sign \(value.sign)), expected \(wanted) (sign \(wanted.sign))"
    }
    return nil
}

extension SparseLUTests {
    // MARK: LU-05.6

    /// The row's test (`verification/lean/SparseLUSolves.lean`, S5 (b)): a basis made of
    /// logical columns alone, position p holding the logical of row π(p) (the column
    /// n + π(p) of [A −I]: the single entry −1 in row π(p)), for m = 1, 2, 3, 5, 17, 40 and
    /// six orders π each, the identity among them. `ftran` of b (by row) returns −b[π(p)] at
    /// position p; `btran` of c (by position) returns −c[π⁻¹(r)] at row r. Bit for bit: the
    /// sign bit is turned and nothing else, so a zero comes back with the other sign, from
    /// both solves (x = b / −1 and v = c / −1, and nothing else touches the value). The
    /// factors: the m logicals as pivots (−1 each, in their own rows), no multiplier, each U
    /// row its pivot's entry alone, the fill ratio 1. The structural columns of the problem
    /// (with an entry of 1e30) are not in the basis and reach nothing.
    @Test func theAllLogicalBasisSolvesExactly() {
        let signBit: UInt64 = 1 << 63
        var solves = 0
        for m in [1, 2, 3, 5, 17, 40] {
            let lp = problemBesideALogicalBasis(rows: m)
            #expect(lp.m == m && lp.n == m + 3 && lp.a.nnz == (m + 3) * min(m, 3), "m=\(m): the problem")
            for (label, rowOf) in positionOrders(m) {
                let tag = "m=\(m) \(label)"
                #expect(rowOf.sorted() == Array(0..<m), "\(tag): not a permutation")
                let lu: SparseLU
                do {
                    lu = try SparseLU(basic: rowOf.map { Int32(lp.n + $0) }, lp: lp)
                } catch {
                    Issue.record("\(tag): the initializer threw \(error)")
                    continue
                }
                // The factors.
                #expect(lu.m == m, "\(tag)")
                #expect(lu.fillRatio == 1, "\(tag): fill ratio \(lu.fillRatio)")
                #expect(lu.pivots.count == m, "\(tag): \(lu.pivots.count) pivots")
                #expect(lu.pivots.map { Int($0.position) }.sorted() == Array(0..<m), "\(tag): the pivots' positions")
                #expect(
                    lu.pivots.allSatisfy { Int($0.row) == rowOf[Int($0.position)] },
                    "\(tag): a pivot is not in the row of its position's logical")
                #expect(lu.pivots.allSatisfy { $0.value.bitPattern == (-1.0).bitPattern }, "\(tag): a pivot is not -1")
                #expect(lu.etas.count == m, "\(tag): \(lu.etas.count) etas")
                #expect(lu.etas.allSatisfy { $0.rows.isEmpty && $0.multipliers.isEmpty }, "\(tag): an eta holds an entry")
                #expect(lu.etas.map(\.pivotRow) == lu.pivots.map(\.row), "\(tag): an eta is not its pivot's")
                #expect(lu.uRows.count == m, "\(tag): \(lu.uRows.count) U rows")
                #expect(
                    zip(lu.uRows, lu.pivots).allSatisfy { row, pivot in
                        row.count == 1 && row[0].position == pivot.position
                            && row[0].value.bitPattern == pivot.value.bitPattern
                    }, "\(tag): a U row is not its pivot's entry alone")
                // The solves.
                var positionOf = [Int](repeating: 0, count: m)
                for (p, r) in rowOf.enumerated() { positionOf[r] = p }
                for (k, values) in exactRightHandSides(m, seed: UInt64(5600 + m)).enumerated() {
                    var x = values
                    lu.ftran(&x)
                    let missX = firstBitDifference(x, (0..<m).map { values[rowOf[$0]].bitPattern ^ signBit })
                    #expect(missX == nil, "\(tag) right-hand side \(k): ftran \(missX ?? "")")
                    var w = values
                    lu.btran(&w)
                    let missW = firstBitDifference(w, (0..<m).map { values[positionOf[$0]].bitPattern ^ signBit })
                    #expect(missW == nil, "\(tag) right-hand side \(k): btran \(missW ?? "")")
                    solves += 2
                }
            }
        }
        #expect(solves == 6 * 6 * 17 * 2)

        // The sign of a zero, written out (m = 2): each solve turns it. In the natural order
        // (+0, −0) comes back (−0, +0); with position 0 holding the logical of row 1 it comes
        // back (+0, −0); from `ftran` and from `btran` alike.
        let two = problemBesideALogicalBasis(rows: 2)
        let zeros: [Double] = [0.0, -0.0]
        #expect(zeros[0].sign == .plus && zeros[1].sign == .minus)
        let zeroCases: [(rowOf: [Int], signs: [FloatingPointSign])] = [([0, 1], [.minus, .plus]), ([1, 0], [.plus, .minus])]
        for (rowOf, signs) in zeroCases {
            guard let lu = try? SparseLU(basic: rowOf.map { Int32(two.n + $0) }, lp: two) else {
                Issue.record("m=2 rows \(rowOf): the initializer threw")
                continue
            }
            var x = zeros
            lu.ftran(&x)
            #expect(x == [0, 0] && x.map(\.sign) == signs, "ftran of (+0, -0), rows \(rowOf): \(x)")
            var w = zeros
            lu.btran(&w)
            #expect(w == [0, 0] && w.map(\.sign) == signs, "btran of (+0, -0), rows \(rowOf): \(w)")
        }
    }

    /// m = 0 (`verification/lean/SparseLUSolves.lean`, S5 (c)): through each of the type's
    /// three initializers an empty basis gives factors without a throw (0 pivots of 0 are
    /// not short of m), with no pivot, no eta and no U row and the fill ratio 1, and both
    /// solves and their two parts leave an empty vector empty. The problems have no row:
    /// one with three structural columns (which can hold no entry) and one with no column.
    @Test func anEmptyBasisSolvesNothing() {
        let withColumns = problemBesideALogicalBasis(rows: 0)
        let bare = CompiledLP(a: SparseCSC.fromTriplets(rows: 0, cols: 0, []), c: [], xl: [], xu: [], rl: [], ru: [])
        #expect(withColumns.m == 0 && withColumns.n == 3 && bare.m == 0 && bare.n == 0)
        var built: [(label: String, lu: SparseLU)] = []
        for (label, lp) in [("no row, three columns", withColumns), ("no row, no column", bare)] {
            do {
                built.append(("init(basic:lp:), \(label)", try SparseLU(basic: [], lp: lp)))
            } catch {
                Issue.record("\(label): the initializer threw \(error)")
            }
            var workspace = Workspace(basic: [], lp: lp)
            let count = workspace.factorize(pivotThreshold: 0.1, dropTolerance: 1e-14, singularityTolerance: 1e-11)
            #expect(count == 0, "\(label): \(count) pivots")
            built.append(("init(factors:) after factorize, \(label)", SparseLU(factors: workspace)))
        }
        built.append(("init(m: 0)", SparseLU(m: 0)))
        built.append(("init(factors:) of a fresh workspace", SparseLU(factors: Workspace(m: 0))))
        #expect(built.count == 6)
        for (label, lu) in built {
            #expect(lu.m == 0, "\(label)")
            #expect(lu.pivots.isEmpty && lu.etas.isEmpty && lu.uRows.isEmpty, "\(label): the factors hold something")
            #expect(lu.fillRatio == 1, "\(label): fill ratio \(lu.fillRatio)")
            var x: [Double] = []
            lu.ftran(&x)
            #expect(x.isEmpty, "\(label): ftran left \(x)")
            var w: [Double] = []
            lu.btran(&w)
            #expect(w.isEmpty, "\(label): btran left \(w)")
            var y: [Double] = []
            lu.solveL(&y)
            #expect(y.isEmpty, "\(label): solveL left \(y)")
            var c: [Double] = []
            let v = lu.solveUTranspose(&c)
            #expect(c.isEmpty && v.isEmpty, "\(label): solveUTranspose left \(c) and returned \(v)")
        }
    }
}

// MARK: - Group LU-06: singular bases (§5.2, "Singularity")

/// The positions that no pivot of the workspace names and the rows that no pivot names, each
/// ascending: what `unpivoted()` has to return, read from `pivots` alone and not from the
/// flags the function reads.
private func leftByThePivots(_ workspace: Workspace) -> (positions: [Int32], rows: [Int32]) {
    let positions = Set(workspace.pivots.map(\.position))
    let rows = Set(workspace.pivots.map(\.row))
    let all = (0..<workspace.m).map { Int32($0) }
    return (all.filter { !positions.contains($0) }, all.filter { !rows.contains($0) })
}

/// Matrices that `factorize` leaves short of m pivots, one of each kind, with the drop and
/// the singularity tolerance of the run, the pivots it ends with, and, where the pivots can
/// be followed by hand, the positions and the rows that are left.
/// - The zero column, the zero row and the two equal columns: the search takes the largest
///   entry (12; 7; the row singleton, then the 2 of row 1 in the lower position), and one
///   singleton follows.
/// - Rank m − 3: the 3 × 3 matrix A of determinant 2 laid out four times. Every minor of A
///   is 0, ±1 or 2, so every pivot is ±1 or ±2, every multiplier ±1, ±2 or ±1/2, and the
///   arithmetic is exact: three pivots, whichever they are.
/// - The tolerance: the singleton 0.25 is below 0.5 times the largest entry. The drop:
///   1.25 − 1 · 1 = 0.25 is below 0.5. The NaN and the overflow: the matrices of LU-04.5.
private func singularKinds() -> [(
    label: String, dense: [[Double]], drop: Double, tolerance: Double, pivots: Int, positions: [Int32]?, rows: [Int32]?
)] {
    let a: [[Double]] = [[1, 1, 0], [0, 1, 1], [1, 0, 1]]
    var tiled = [[Double]](repeating: [Double](repeating: 0, count: 6), count: 6)
    for i in 0..<6 {
        for j in 0..<6 { tiled[i][j] = a[i % 3][j % 3] }
    }
    return [
        ("a zero column", [[1, 0, 2], [3, 0, 7], [5, 0, 12]], 1e-14, 1e-11, 2, [1], [1]),
        ("a zero row", [[1, 2, 3], [0, 0, 0], [4, 5, 7]], 1e-14, 1e-11, 2, [1], [1]),
        ("two equal columns", [[1, 0, 1], [2, 1, 2], [0, 1, 0]], 1e-14, 1e-11, 2, [2], [0]),
        ("rank m − 3", tiled, 1e-14, 1e-11, 3, nil, nil),
        ("the zero matrix", [[0, 0, 0], [0, 0, 0], [0, 0, 0]], 1e-14, 1e-11, 0, [0, 1, 2], [0, 1, 2]),
        ("1 × 1 zero", [[0]], 1e-14, 1e-11, 0, [0], [0]),
        ("cut short by the singularity tolerance", [[1, 0], [0, 0.25]], 1e-14, 0.5, 1, [1], [1]),
        ("cut short by a drop", [[4, 1], [4, 1.25]], 0.5, 1e-11, 1, [1], [1]),
        ("cut short by a NaN", [[2, 1, 0], [.nan, 3, 1], [0, 1, 4]], 1e-14, 1e-11, 2, [0], [0]),
        (
            "cut short by an overflow", [[4e300, 1e308, 0], [-8e300, 1e308, 1e300], [0, 1e300, 2e300]],
            1e-14, 1e-11, 2, [1], [1]
        ),
    ]
}

extension SparseLUTests {
    // MARK: LU-06.1

    /// Row LU-06.1: a 3 × 3 matrix with one zero column gives one position, the zero
    /// column's, and one row, which is still active. The two other columns are those of the
    /// proofs' example (`verification/lean/SparseLUSolves.lean`, S6 (b)); the zero column
    /// stands in each of the three positions, and for the proofs' own matrix (the zero
    /// column in the middle) the pivots are followed by hand: the 12 of (2, 2), then the row
    /// singleton of (0, 0), which empties row 1.
    @Test func aZeroColumnIsReportedWithAnActiveRow() {
        let columns: [[Double]] = [[1, 3, 5], [2, 7, 12]]
        for zero in 0..<3 {
            var dense = [[Double]](repeating: [0, 0, 0], count: 3)
            for (k, p) in (0..<3).filter({ $0 != zero }).enumerated() {
                for i in 0..<3 { dense[i][p] = columns[k][i] }
            }
            let problem = basisProblem(of: dense)
            for (way, start) in [("by hand", handBuilt(dense)), ("from a basis", Workspace(basic: problem.basic, lp: problem.lp))] {
                var workspace = start
                let count = workspace.factorize(pivotThreshold: 0.1, dropTolerance: 1e-14, singularityTolerance: 1e-11)
                let left = workspace.unpivoted()
                let label = "zero column \(zero), \(way)"
                #expect(count == 2, "\(label): \(count) pivots")
                #expect(left.positions == [Int32(zero)], "\(label): positions \(left.positions)")
                #expect(left.rows.count == 1, "\(label): rows \(left.rows)")
                #expect(left.rows.allSatisfy { workspace.rowActive[Int($0)] }, "\(label): row \(left.rows) is not active")
                #expect(left.rows == leftByThePivots(workspace).rows, "\(label): rows \(left.rows)")
                if zero == 1 {
                    #expect(workspace.pivots.map(\.row) == [2, 0] && workspace.pivots.map(\.position) == [2, 0], "\(label)")
                    #expect(left.rows == [1], "\(label): rows \(left.rows)")
                }
            }
        }
    }

    /// As many rows as positions are left at every exit of `factorize`
    /// (`verification/lean/SparseLUSolves.lean`, S6 (a)): m minus the pivots of each, both
    /// ascending, the positions exactly those no pivot names and the rows exactly those no
    /// pivot names, on a singular matrix of each kind (`singularKinds()`), whatever cut the
    /// run short. Before `factorize` everything is left; after a complete one nothing (the
    /// 76 matrices of LU-04); and between the pivots of a run taken one step at a time the
    /// two lists follow the pivots.
    @Test func asManyRowsAsPositionsAreLeftAtEveryExit() {
        for kind in singularKinds() {
            let m = kind.dense.count
            let everything = (0..<m).map { Int32($0) }
            var workspace = handBuilt(kind.dense)
            let before = workspace.unpivoted()
            #expect(before.positions == everything && before.rows == everything, "\(kind.label): before factorize \(before)")
            let count = workspace.factorize(pivotThreshold: 0.1, dropTolerance: kind.drop, singularityTolerance: kind.tolerance)
            let left = workspace.unpivoted()
            let expected = leftByThePivots(workspace)
            #expect(count == kind.pivots, "\(kind.label): \(count) pivots")
            #expect(left.positions.count == m - count && left.rows.count == m - count, "\(kind.label): \(left) after \(count) pivots")
            #expect(left.positions == expected.positions, "\(kind.label): positions \(left.positions), the pivots leave \(expected.positions)")
            #expect(left.rows == expected.rows, "\(kind.label): rows \(left.rows), the pivots leave \(expected.rows)")
            #expect(left.positions.allSatisfy { workspace.positionActive[Int($0)] }, "\(kind.label): a position that is not active")
            #expect(left.rows.allSatisfy { workspace.rowActive[Int($0)] }, "\(kind.label): a row that is not active")
            if let positions = kind.positions { #expect(left.positions == positions, "\(kind.label): positions \(left.positions)") }
            if let rows = kind.rows { #expect(left.rows == rows, "\(kind.label): rows \(left.rows)") }
            expectConsistent(workspace, kind.label)
            let again = workspace.unpivoted()
            #expect(again.positions == left.positions && again.rows == left.rows, "\(kind.label): a second call")
        }
        // No row and no position: nothing is left of nothing.
        let none = Workspace(m: 0).unpivoted()
        #expect(none.positions.isEmpty && none.rows.isEmpty)
        // Before `factorize` everything, after a complete one nothing.
        for (label, lp, basic) in matricesOfLU04() {
            var workspace = Workspace(basic: basic, lp: lp)
            let before = workspace.unpivoted()
            let count = workspace.factorize(pivotThreshold: 0.1, dropTolerance: 1e-14, singularityTolerance: 1e-11)
            let after = workspace.unpivoted()
            let everything = (0..<lp.m).map { Int32($0) }
            #expect(before.positions == everything && before.rows == everything, "\(label): before factorize")
            #expect(count == lp.m && after.positions.isEmpty && after.rows.isEmpty, "\(label): \(after) after \(count) pivots")
        }
        // Between the pivots, one step of the search at a time (m = 4 and m = 12).
        var steps = 0
        for (label, _, lp, basic) in mixedBasisCases().prefix(12) {
            var workspace = Workspace(basic: basic, lp: lp)
            while let pivot = workspace.choosePivot(singularityTolerance: 1e-11),
                workspace.eliminate(row: pivot.row, position: pivot.position)
            {
                steps += 1
                let left = workspace.unpivoted()
                let expected = leftByThePivots(workspace)
                let short = lp.m - workspace.pivots.count
                if left.positions != expected.positions || left.rows != expected.rows || left.positions.count != short || left.rows.count != short {
                    Issue.record("\(label): after \(workspace.pivots.count) pivots \(left), the pivots leave \(expected)")
                    break
                }
            }
            #expect(workspace.pivots.count == lp.m, "\(label): \(workspace.pivots.count) pivots")
        }
        #expect(steps == 4 * 4 + 8 * 12, "\(steps) steps")
    }

    /// Flags written by hand so that a row is inactive without a pivot: there are no longer
    /// as many rows as positions, and `unpivoted()` stops the process (a precondition)
    /// rather than return lists that cannot be paired. No pivot function leaves such flags.
    @Test func listsThatCannotBePairedStopUnpivoted() async {
        await #expect(processExitsWith: .failure) {
            var bent = SparseLU.Workspace(m: 3)
            bent.rowActive[0] = false
            _ = bent.unpivoted()
        }
    }
}

/// The two lists the initializer throws for this basis: `nil` when it factors, and when it
/// throws another error (which is recorded).
private func thrownReport(
    basic: [Int32], lp: CompiledLP, dropTolerance: Double = 1e-14, singularityTolerance: Double = 1e-11
) -> (positions: [Int32], rows: [Int32])? {
    do {
        _ = try SparseLU(basic: basic, lp: lp, dropTolerance: dropTolerance, singularityTolerance: singularityTolerance)
        return nil
    } catch {
        guard case .singular(let positions, let rows) = error else {
            Issue.record("unexpected error \(error)")
            return nil
        }
        return (positions, rows)
    }
}

/// What `factorize` leaves of this basis (`unpivoted()`, step 1): what the initializer has
/// to throw when the run is short of m.
private func leftAfterFactorize(
    basic: [Int32], lp: CompiledLP, dropTolerance: Double = 1e-14, singularityTolerance: Double = 1e-11
) -> (positions: [Int32], rows: [Int32]) {
    var workspace = Workspace(basic: basic, lp: lp)
    _ = workspace.factorize(pivotThreshold: 0.1, dropTolerance: dropTolerance, singularityTolerance: singularityTolerance)
    return workspace.unpivoted()
}

/// The basis with each of `positions` holding the logical column of the row paired with it:
/// the repair of the simplex (`repairBasis`), and of `repair` in `BasisFactorizationTests`.
private func withLogicals(_ basic: [Int32], lp: CompiledLP, positions: [Int32], rows: [Int32]) -> [Int32] {
    var basis = basic
    for (position, row) in zip(positions, rows) { basis[Int(position)] = Int32(lp.n) + row }
    return basis
}

/// Whether the dense solver (`dgesv`, which knows nothing of the sparse factorization) solves
/// B·x = (1, …, 1) for this basis: a solution, no entry above 1e9 times the largest entry of
/// B (or 1e9, for a B of small entries), a residual of at most 1e-6. An exactly singular
/// matrix of small whole numbers has none; a basis that is singular up to the rounding has a
/// solution far above that; the solution of a big-M basis is of the size of M.
private func denseSolves(_ basic: [Int32], _ lp: CompiledLP) -> Bool {
    let b = basisMatrix(basic, lp)
    let ones = [Double](repeating: 1, count: lp.m)
    guard let x = denseSolve(b, ones), x.allSatisfy(\.isFinite) else { return false }
    let largest = max(1, b.storage.map(\.magnitude).max() ?? 0)
    return (x.map(\.magnitude).max() ?? 0) <= 1e9 * largest && residual(b, x, ones) <= 1e-6
}

extension SparseLUTests {
    // MARK: LU-06.2

    /// Row LU-06.2, on the case data of `aRepeatedColumnIsReportedAndRepaired`
    /// (`BasisFactorizationTests`): column 2 in positions 3 and 9, in position 12 too for
    /// every third seed, and wherever the mixed basis already had it. Two equal columns
    /// cannot both be pivoted, so of k repeats at least k − 1 are reported; here exactly
    /// k − 1 are, every reported position is one of the repeats, and which of them is kept
    /// is the pivot order's choice. The rows are as many, ascending, and what is thrown is
    /// what `factorize` leaves (`unpivoted()`). The dense factorization's report on the
    /// same basis is printed beside it, not asserted.
    @Test func aRepeatedColumnIsReportedBySparseLU() {
        for seed in 0..<12 {
            let lp = matrixLP(rows: 14, density: 0.3, seed: UInt64(seed))
            var basic = mixedBasis(lp, structural: 0.8, seed: UInt64(seed) &+ 50)
            basic[3] = 2
            basic[9] = 2
            if seed % 3 == 0 { basic[12] = 2 }
            let repeats = (0..<14).filter { basic[$0] == 2 }.map { Int32($0) }
            guard let report = thrownReport(basic: basic, lp: lp) else {
                Issue.record("seed \(seed): a basis with a repeated column factored")
                continue
            }
            #expect(report.positions.count == repeats.count - 1, "seed \(seed): positions \(report.positions) for the repeats \(repeats)")
            #expect(report.positions.allSatisfy { repeats.contains($0) }, "seed \(seed): positions \(report.positions) are not all among the repeats \(repeats)")
            #expect(report.rows.count == report.positions.count, "seed \(seed): \(report)")
            for list in [report.positions, report.rows] {
                #expect(list == Set(list).sorted() && list.allSatisfy { $0 >= 0 && $0 < 14 }, "seed \(seed): \(list) is not ascending in 0..<14")
            }
            let left = leftAfterFactorize(basic: basic, lp: lp)
            #expect(report.positions == left.positions && report.rows == left.rows, "seed \(seed): thrown \(report), left \(left)")
            var dense = DenseLUBasis()
            var denseReport = "factored"
            do { try dense.refactor(basic: basic, lp: lp) } catch { denseReport = "\(error)" }
            print("LU-06.2 aRepeatedColumnIsReportedBySparseLU seed \(seed): repeats \(repeats); sparse positions \(report.positions) rows \(report.rows); dense \(denseReport)")
        }
    }

    /// Short of m pivots the initializer throws `.singular` with the two lists that
    /// `unpivoted()` reads off its workspace, whatever cut the run short: every kind of
    /// `singularKinds()`, with the lists that can be followed by hand; and a basis that
    /// names a logical column twice.
    @Test func theInitializerThrowsWhatFactorizeLeaves() {
        for kind in singularKinds() {
            let problem = basisProblem(of: kind.dense)
            let short = kind.dense.count - kind.pivots
            let left = leftAfterFactorize(
                basic: problem.basic, lp: problem.lp, dropTolerance: kind.drop, singularityTolerance: kind.tolerance)
            guard
                let report = thrownReport(
                    basic: problem.basic, lp: problem.lp, dropTolerance: kind.drop, singularityTolerance: kind.tolerance)
            else {
                Issue.record("\(kind.label): the initializer did not throw `.singular`")
                continue
            }
            #expect(report.positions == left.positions && report.rows == left.rows, "\(kind.label): thrown \(report), left \(left)")
            #expect(report.positions.count == short && report.rows.count == short, "\(kind.label): \(report), \(short) short of m")
            if let positions = kind.positions { #expect(report.positions == positions, "\(kind.label): positions \(report.positions)") }
            if let rows = kind.rows { #expect(report.rows == rows, "\(kind.label): rows \(report.rows)") }
        }
        // The logical of row 4 in positions 1 and 4: one of the two is reported.
        let lp = matrixLP(rows: 6, density: 0.5, seed: 9)
        var basic = (0..<6).map { Int32($0) }
        basic[1] = Int32(lp.n + 4)
        basic[4] = Int32(lp.n + 4)
        let logical = thrownReport(basic: basic, lp: lp)
        let left = leftAfterFactorize(basic: basic, lp: lp)
        #expect(logical?.positions.count == 1 && logical?.rows.count == 1, "a logical named twice: \(String(describing: logical))")
        #expect([1, 4].contains(logical?.positions.first ?? -1), "a logical named twice: \(String(describing: logical))")
        #expect(logical?.positions == left.positions && logical?.rows == left.rows, "a logical named twice: left \(left)")
    }

    /// The pairing. The lists pair the k-th position without a pivot with the k-th active
    /// row; what the repair needs is that the row is ACTIVE
    /// (`verification/lean/SparseLUSolves.lean`, S6 (b) and S8 (c)), and the proof is for one
    /// replaced position. Here, with the dense solver as the judge:
    /// - S8 (c)'s matrix [[1, 0], [0, 0]]: the report names the active row 1; its logical
    ///   repairs the basis, the logical of the pivoted row 0 leaves it singular.
    /// - Rank m − 3 (three positions, three rows): each of the six pairings repairs it.
    /// - The row's case data (one to three positions): the pairing in order and the pairing
    ///   in reverse both repair it.
    /// So every pairing of the two lists is a repair on these cases; the ascending one is
    /// the one reported.
    @Test func everyPairingOfTheReportedPositionsWithTheReportedRowsRepairs() {
        let corner = basisProblem(of: [[1, 0], [0, 0]])
        let cornerReport = thrownReport(basic: corner.basic, lp: corner.lp)
        #expect(cornerReport?.positions == [1] && cornerReport?.rows == [1], "S8 (c): \(String(describing: cornerReport))")
        #expect(denseSolves(withLogicals(corner.basic, lp: corner.lp, positions: [1], rows: [1]), corner.lp), "the logical of the active row")
        #expect(!denseSolves(withLogicals(corner.basic, lp: corner.lp, positions: [1], rows: [0]), corner.lp), "the logical of the pivoted row")

        let tiled = basisProblem(of: singularKinds()[3].dense)
        #expect(!denseSolves(tiled.basic, tiled.lp), "rank m − 3 is singular")
        if let report = thrownReport(basic: tiled.basic, lp: tiled.lp), report.positions.count == 3, report.rows.count == 3 {
            for order in [[0, 1, 2], [0, 2, 1], [1, 0, 2], [1, 2, 0], [2, 0, 1], [2, 1, 0]] {
                let rows = order.map { report.rows[$0] }
                let basis = withLogicals(tiled.basic, lp: tiled.lp, positions: report.positions, rows: rows)
                #expect(denseSolves(basis, tiled.lp), "rank m − 3: positions \(report.positions) with rows \(rows)")
            }
        } else {
            Issue.record("rank m − 3: three positions and three rows were expected")
        }

        var severalPositions = 0
        for seed in 0..<12 {
            let lp = matrixLP(rows: 14, density: 0.3, seed: UInt64(seed))
            var basic = mixedBasis(lp, structural: 0.8, seed: UInt64(seed) &+ 50)
            basic[3] = 2
            basic[9] = 2
            if seed % 3 == 0 { basic[12] = 2 }
            guard let report = thrownReport(basic: basic, lp: lp), !report.positions.isEmpty, report.positions.count == report.rows.count else {
                Issue.record("seed \(seed): no report to repair with")
                continue
            }
            if report.positions.count > 1 { severalPositions += 1 }
            for rows in [report.rows, report.rows.reversed()] {
                let basis = withLogicals(basic, lp: lp, positions: report.positions, rows: rows)
                #expect(denseSolves(basis, lp), "seed \(seed): positions \(report.positions) with rows \(rows)")
            }
        }
        #expect(severalPositions >= 4, "\(severalPositions) seeds with more than one position")
    }

    /// A basis that is invertible and that the floor of §5.2 refuses (1e-11 times the
    /// largest entry of B is above the −1 of a logical): G2 of LU-05, diag(1e12, −1), and
    /// the big-M basis [[−1, 1e12], [0, 1]] of the review of LU-05.1. That they are refused
    /// is those findings' (red in their own suites), not this test's. While they are
    /// refused the report names a column of an invertible basis; this test asks only that
    /// such a report is one the repair can use (S6: the run stopped short for the rule's
    /// reason, and the rows left are still active): lists that are not empty, as many rows as
    /// positions, what `factorize` left, and a repaired basis that is invertible. It asks
    /// nothing of a basis that factors.
    @Test func aReportOnAnInvertibleBasisPairsActiveRowsToo() {
        func problem(_ column: [Double], _ basic: [Int32]) -> (lp: CompiledLP, basic: [Int32]) {
            let entries = column.enumerated().filter { $0.element != 0 }.map { (row: $0.offset, col: 0, value: $0.element) }
            let lp = CompiledLP(a: SparseCSC.fromTriplets(rows: 2, cols: 1, entries), c: [0], xl: [0], xu: [inf], rl: [0, 0], ru: [1, 1])
            return (lp, basic)
        }
        let cases = [
            ("diag(1e12, −1), a column and the logical of row 1", problem([1e12, 0], [0, 2])),
            ("[[−1, 1e12], [0, 1]], the logical of row 0 and a big-M column", problem([1e12, 1], [1, 0])),
        ]
        for (label, (lp, basic)) in cases {
            #expect(denseSolves(basic, lp), "\(label): the basis is invertible")
            guard let report = thrownReport(basic: basic, lp: lp) else { continue }
            let left = leftAfterFactorize(basic: basic, lp: lp)
            #expect(!report.positions.isEmpty && report.positions.count == report.rows.count, "\(label): \(report)")
            #expect(report.positions == left.positions && report.rows == left.rows, "\(label): thrown \(report), left \(left)")
            let basis = withLogicals(basic, lp: lp, positions: report.positions, rows: report.rows)
            #expect(denseSolves(basis, lp), "\(label): the repaired basis \(basis) is not invertible")
            print("LU-06.2 a report on an invertible basis, \(label): positions \(report.positions) rows \(report.rows), repaired basis \(basis)")
        }
    }
}

/// The repair of the simplex as `repair` in `BasisFactorizationTests` does it, on `SparseLU`:
/// while the initializer throws `.singular`, every reported position takes the logical of the
/// row paired with it (`withLogicals`), in as many rounds as the reports ask for (a repair can
/// need a second one). `nil` when a throw cannot be repaired with: another error, lists that
/// are empty or of two lengths, a report that changes nothing, or more than m rounds.
private func repairBySparseLU(_ basic: inout [Int32], lp: CompiledLP) -> (factorization: SparseLU, rounds: Int)? {
    for round in 0...lp.m {
        do {
            return (try SparseLU(basic: basic, lp: lp), round)
        } catch {
            guard case .singular(let positions, let rows) = error, !positions.isEmpty, positions.count == rows.count else {
                return nil
            }
            let next = withLogicals(basic, lp: lp, positions: positions, rows: rows)
            if next == basic { return nil }
            basic = next
        }
    }
    return nil
}

extension SparseLUTests {
    // MARK: LU-06.3

    /// Row LU-06.3, the sparse twin of `aRepeatedColumnIsReportedAndRepaired`
    /// (`BasisFactorizationTests`), on its case data: the basis with the repeated column is
    /// thrown, the logicals of the reported rows take the reported positions, the repaired
    /// basis factors, and `ftran` (and `btran`, as the dense test) solves it as `dgesv` does,
    /// to 1e-8 of the solution. The rounds each seed needed are printed.
    @Test func aRepeatedColumnIsReportedAndRepairedBySparseLU() {
        var rounds: [Int] = []
        for seed in 0..<12 {
            let lp = matrixLP(rows: 14, density: 0.3, seed: UInt64(seed))
            var basic = mixedBasis(lp, structural: 0.8, seed: UInt64(seed) &+ 50)
            basic[3] = 2
            basic[9] = 2
            if seed % 3 == 0 { basic[12] = 2 }
            #expect(thrownReport(basic: basic, lp: lp) != nil, "seed \(seed): a basis with a repeated column factored")
            guard let repaired = repairBySparseLU(&basic, lp: lp) else {
                Issue.record("seed \(seed): the repair did not converge")
                continue
            }
            #expect(repaired.rounds >= 1, "seed \(seed): nothing was repaired")
            rounds.append(repaired.rounds)
            let b = basisMatrix(basic, lp)
            var rng = SeededGenerator(seed: UInt64(seed))
            for k in 0..<3 {
                let rhs = randomVector(lp.m, &rng, in: -5...5)
                guard let x = denseSolve(b, rhs), let y = denseSolve(b.transposed(), rhs) else {
                    Issue.record("seed \(seed): the reference solve failed")
                    continue
                }
                var forward = rhs
                repaired.factorization.ftran(&forward)
                var backward = rhs
                repaired.factorization.btran(&backward)
                #expect(forward.count == lp.m && forward.allSatisfy(\.isFinite), "seed \(seed), \(k): ftran \(forward)")
                #expect(backward.count == lp.m && backward.allSatisfy(\.isFinite), "seed \(seed), \(k): btran \(backward)")
                #expect(maxDifference(forward, x) <= 1e-8 * (1 + Vec.maxAbs(x)), "seed \(seed), \(k): ftran")
                #expect(maxDifference(backward, y) <= 1e-8 * (1 + Vec.maxAbs(y)), "seed \(seed), \(k): btran")
            }
        }
        print("LU-06.3 aRepeatedColumnIsReportedAndRepairedBySparseLU: rounds by seed \(rounds)")
    }
}

// MARK: - LU-06.4: the two other singular cases; a scaled column beside both factorizations

/// What `DenseLUBasis` says of this basis: `nil` when it factors, the two lists of its
/// `.singular`, and two empty lists for any other error.
private func denseReport(_ basic: [Int32], _ lp: CompiledLP) -> (positions: [Int32], rows: [Int32])? {
    var dense = DenseLUBasis()
    do {
        try dense.refactor(basic: basic, lp: lp)
        return nil
    } catch {
        guard case .singular(let positions, let rows) = error else { return ([], []) }
        return (positions, rows)
    }
}

/// `ftran` and `btran` of a factored basis against `dgesv` on the basis's own matrix
/// (`denseSolve` of B and of its transpose) on three right-hand sides: each within 1e-8 of
/// 1 + the largest entry of the reference solution, as the test of LU-06.3 asks. Returns
/// the largest difference over that scale.
private func worstSolveError(_ lu: SparseLU, basic: [Int32], lp: CompiledLP, seed: UInt64, _ label: String) -> Double {
    let b = basisMatrix(basic, lp)
    var rng = SeededGenerator(seed: seed)
    var worst = 0.0
    for k in 0..<3 {
        let rhs = randomVector(lp.m, &rng, in: -5...5)
        guard let x = denseSolve(b, rhs), let y = denseSolve(b.transposed(), rhs) else {
            Issue.record("\(label): the reference solve failed")
            continue
        }
        var forward = rhs
        lu.ftran(&forward)
        var backward = rhs
        lu.btran(&backward)
        #expect(forward.allSatisfy(\.isFinite) && backward.allSatisfy(\.isFinite), "\(label), \(k): a solve is not finite")
        let ftranError = maxDifference(forward, x) / (1 + Vec.maxAbs(x))
        let btranError = maxDifference(backward, y) / (1 + Vec.maxAbs(y))
        #expect(ftranError <= 1e-8, "\(label), \(k): ftran is off by \(ftranError) of the solution")
        #expect(btranError <= 1e-8, "\(label), \(k): btran is off by \(btranError) of the solution")
        worst = max(worst, ftranError, btranError)
    }
    return worst
}

/// A column in words: `x3` for the structural column 3, `s1` for the logical of row 1.
private func columnName(_ column: Int32, _ lp: CompiledLP) -> String {
    Int(column) < lp.n ? "x\(column)" : "s\(Int(column) - lp.n)"
}

/// A basis in words, position by position.
private func columnNames(_ basic: [Int32], _ lp: CompiledLP) -> String {
    "[" + basic.map { columnName($0, lp) }.joined(separator: ", ") + "]"
}

/// `lp` with column `j` of A times `factor`: the basis matrix of a basis that holds j has
/// that position's column scaled and nothing else changed.
private func scalingColumn(_ j: Int, of lp: CompiledLP, by factor: Double) -> CompiledLP {
    var values = lp.a.values
    for p in lp.a.range(ofColumn: j) { values[p] *= factor }
    let a = SparseCSC(rows: Int32(lp.m), cols: Int32(lp.n), colStart: lp.a.colStart, rowIndex: lp.a.rowIndex, values: values)
    return CompiledLP(a: a, c: lp.c, xl: lp.xl, xu: lp.xu, rl: lp.rl, ru: lp.ru)
}

/// `SimplexEngine.repairBasis` on a basis alone (a copy of what
/// `Sources/ZTronLPSimplex/SimplexEngine.swift` does to `head`: read, not called, the engine
/// is not reachable from this target): each reported position takes the logical of the row
/// paired with it or, when that logical is basic already, the first logical that is not; a
/// position for which no logical is left stays as it is.
private func engineRepair(_ basic: [Int32], lp: CompiledLP, positions: [Int32], rows: [Int32]) -> [Int32] {
    var basis = basic
    var logicalIsBasic = [Bool](repeating: false, count: lp.m)
    for column in basis where Int(column) >= lp.n { logicalIsBasic[Int(column) - lp.n] = true }
    for (position, row) in zip(positions, rows) {
        var entering = Int(row)
        if logicalIsBasic[entering] {
            guard let other = logicalIsBasic.firstIndex(of: false) else { continue }
            entering = other
        }
        let evicted = Int(basis[Int(position)])
        if evicted >= lp.n { logicalIsBasic[evicted - lp.n] = false }
        basis[Int(position)] = Int32(lp.n + entering)
        logicalIsBasic[entering] = true
    }
    return basis
}

/// `SimplexEngine.refactorize` on a basis alone, from the first report on (the same copy):
/// a `.singular` with positions is repaired by `engineRepair`, at most four times; a fifth
/// failure, or empty lists, puts the all-logical basis in. `report` stands for the
/// factorization: `nil` when the basis factors.
private func engineRefactorize(
    _ basic: [Int32], lp: CompiledLP, first: (positions: [Int32], rows: [Int32]),
    report: ([Int32]) -> (positions: [Int32], rows: [Int32])?
) -> (basis: [Int32], repairs: Int, allLogical: Bool) {
    var basis = basic
    var found = first
    var repairs = 0
    while true {
        guard repairs < 4, !found.positions.isEmpty, found.positions.count == found.rows.count else {
            return ((0..<lp.m).map { Int32(lp.n + $0) }, repairs, true)
        }
        basis = engineRepair(basis, lp: lp, positions: found.positions, rows: found.rows)
        repairs += 1
        guard let next = report(basis) else { return (basis, repairs, false) }
        found = next
    }
}

/// The counts of one factorization on one line of the table of LU-06.4.
private struct PathTally {
    var refused = 0
    var positions = 0
    var lost = 0
    var scaledOut = 0
    var allLogical = 0

    /// One refused basis: its first report, and where the engine's loop ends with it.
    mutating func add(
        _ basic: [Int32], lp: CompiledLP, column: Int, first: (positions: [Int32], rows: [Int32]),
        report: ([Int32]) -> (positions: [Int32], rows: [Int32])?
    ) {
        refused += 1
        positions += first.positions.count
        let end = engineRefactorize(basic, lp: lp, first: first, report: report)
        lost += basic.filter { Int($0) < lp.n }.count - end.basis.filter { Int($0) < lp.n }.count
        scaledOut += end.basis.contains(Int32(column)) ? 0 : 1
        allLogical += end.allLogical ? 1 : 0
    }
}

extension SparseLUTests {
    // MARK: LU-06.4

    /// Row LU-06.4, the sparse twin of `linearlyDependentColumnsAreReportedAndRepaired`
    /// (`BasisFactorizationTests`), on its case data: a dense 9 × 9 basis whose column 2 is
    /// column 0 + column 1, so no two columns are equal and the rank is 8. One position is
    /// thrown, one of the three dependent ones (the eight pivoted columns are independent, so
    /// they cannot hold all three), with one row; the logicals of the reported rows repair
    /// the basis, one logical a round as in the dense test; `ftran` and `btran` solve the
    /// repaired basis as `dgesv` does. The dense factorization's report is printed beside
    /// it, not asserted.
    @Test func linearlyDependentColumnsAreReportedAndRepairedBySparseLU() {
        var rng = SeededGenerator(seed: 77)
        let m = 9
        var dense = randomDense(rows: m, cols: m, &rng)
        for i in 0..<m { dense[i, 2] = dense[i, 0] + dense[i, 1] }
        var entries: [(row: Int, col: Int, value: Double)] = []
        for j in 0..<m { for i in 0..<m { entries.append((i, j, dense[i, j])) } }
        let lp = CompiledLP(
            a: SparseCSC.fromTriplets(rows: m, cols: m, entries), c: [Double](repeating: 0, count: m),
            xl: [Double](repeating: 0, count: m), xu: [Double](repeating: inf, count: m),
            rl: [Double](repeating: 0, count: m), ru: [Double](repeating: 0, count: m))
        var basic = (0..<m).map { Int32($0) }
        let report = thrownReport(basic: basic, lp: lp)
        #expect(report != nil, "a basis of rank m − 1 factored")
        #expect(report?.positions.count == 1 && report?.rows.count == 1, "\(String(describing: report))")
        #expect([0, 1, 2].contains(report?.positions.first ?? -1), "the position \(String(describing: report?.positions)) is not one of the dependent columns")
        let denseSays = denseReport(basic, lp)
        guard let repaired = repairBySparseLU(&basic, lp: lp) else {
            Issue.record("the repair did not converge")
            return
        }
        #expect(repaired.rounds >= 1, "nothing was repaired")
        #expect(basic.filter { Int($0) >= lp.n }.count == repaired.rounds, "one logical a round: \(columnNames(basic, lp)) after \(repaired.rounds) rounds")
        let worst = worstSolveError(repaired.factorization, basic: basic, lp: lp, seed: 1, "the repaired dependent basis")
        print("LU-06.4 linearlyDependentColumnsAreReportedAndRepairedBySparseLU: sparse \(String(describing: report)), repaired \(columnNames(basic, lp)) in \(repaired.rounds) round(s), worst solve error \(worst); dense \(String(describing: denseSays))")
    }

    /// Row LU-06.4, the sparse twin of `aNearlySingularBasisIsTreatedAsSingularByDenseLU`, on
    /// its case data: positions 0 and 1 hold two columns that differ by 1e-13 in one row. The
    /// largest entry of B is 3, so the floor of §5.2 is 3e-11 at the default tolerance and
    /// what is left of the second column is refused: one position, one of the two, and one
    /// row. With the tolerance switched off the same basis factors (and is useless), as in
    /// the dense test, and its smallest pivot is that 1e-13. The floor is the tolerance times
    /// the largest entry of B: a tolerance of half that pivot over 3 factors, one of twice it
    /// throws. (The largest pivot is 3 here too: this case does not tell the largest entry
    /// from the largest pivot, where the two factorizations differ.) The repaired basis
    /// factors and solves as `dgesv` does. Point (ii) of the step, what the dense
    /// factorization reports on the same basis and the basis its report repairs to, is
    /// printed beside it, not asserted.
    @Test func aNearlySingularBasisIsTreatedAsSingularBySparseLU() {
        let m = 6
        var entries: [(row: Int, col: Int, value: Double)] = []
        for j in 0..<m {
            for i in 0..<m { entries.append((i, j, i == j ? 3 : 1 / Double(1 + i + j))) }
        }
        for i in 0..<m { entries.append((i, m, (i == 0 ? 3 : 1 / Double(1 + i)) + (i == 2 ? 1e-13 : 0))) }
        let lp = CompiledLP(
            a: SparseCSC.fromTriplets(rows: m, cols: m + 1, entries), c: [Double](repeating: 0, count: m + 1),
            xl: [Double](repeating: 0, count: m + 1), xu: [Double](repeating: inf, count: m + 1),
            rl: [Double](repeating: 0, count: m), ru: [Double](repeating: 0, count: m))
        let basic: [Int32] = [0, 6, 2, 3, 4, 5]
        let largest = basisMatrix(basic, lp).storage.map(\.magnitude).max() ?? 0
        #expect(largest == 3, "the largest entry of B is \(largest)")

        let report = thrownReport(basic: basic, lp: lp)
        #expect(report != nil, "the nearly singular basis factored at the default tolerance")
        #expect(report?.positions.count == 1 && report?.rows.count == 1, "\(String(describing: report))")
        #expect([0, 1].contains(report?.positions.first ?? -1), "the position \(String(describing: report?.positions)) is not one of the two columns")

        var smallest = 0.0
        if let lax = try? SparseLU(basic: basic, lp: lp, singularityTolerance: 0) {
            smallest = lax.pivots.map(\.value.magnitude).min() ?? 0
        } else {
            Issue.record("with the tolerance switched off the basis did not factor")
        }
        #expect(smallest > 0.5e-13 && smallest < 2e-13, "the smallest pivot is \(smallest)")
        #expect(smallest <= 1e-11 * largest, "the smallest pivot \(smallest) is above the default floor")
        let under = thrownReport(basic: basic, lp: lp, singularityTolerance: 0.5 * smallest / largest)
        #expect(under == nil, "a floor of half the smallest pivot refused the basis: \(String(describing: under))")
        let over = thrownReport(basic: basic, lp: lp, singularityTolerance: 2 * smallest / largest)
        #expect(over != nil, "a floor of twice the smallest pivot let the basis through")

        let denseSays = denseReport(basic, lp)
        let denseBasis = denseSays.map { withLogicals(basic, lp: lp, positions: $0.positions, rows: $0.rows) }
        let denseWords = denseBasis.map { "\(columnNames($0, lp)), invertible by dgesv: \(denseSolves($0, lp))" } ?? "nothing to repair"
        var repairedBasis = basic
        if let repaired = repairBySparseLU(&repairedBasis, lp: lp) {
            #expect(repaired.rounds >= 1, "nothing was repaired")
            let worst = worstSolveError(repaired.factorization, basic: repairedBasis, lp: lp, seed: 6, "the repaired nearly singular basis")
            let same = denseBasis == repairedBasis
            print("LU-06.4 aNearlySingularBasisIsTreatedAsSingularBySparseLU: smallest pivot with the tolerance off \(smallest); sparse \(String(describing: report)), repaired \(columnNames(repairedBasis, lp)) in \(repaired.rounds) round(s), worst solve error \(worst); dense \(String(describing: denseSays)), repaired \(denseWords); the same repaired basis: \(same)")
        } else {
            Issue.record("the repair did not converge")
        }
    }

    /// The measurement of row LU-06.4 (point (iii) of the step; no rule is built on it): the
    /// 40 bases of `randomSparseFamily()`, each with one structural column of its basis times
    /// 1e±k, k = 6, 9, 12, 15 (the first structural position from `seed mod m` on, around
    /// the end). Such a basis is invertible, and after column scaling it is the basis as it
    /// stands, which `dgesv` solves (asserted). Counted for each factor: how often
    /// `DenseLUBasis` and `SparseLU` throw `.singular`, how many positions they report, and
    /// what `SimplexEngine.refactorize` would make of each report (`engineRefactorize`, a
    /// copy of the engine's loop: read, not called): structural columns lost, whether the
    /// scaled column is put out, whether the loop falls back to the all-logical basis (a
    /// basis that the repairs alone leave without a structural column is not counted
    /// there: it shows in the columns lost). The lines are
    /// the counts as measured on 2026-12-22 under the rule of §5.2 and that of `DenseLU`: a
    /// record for the owner's decision, not a requirement; a changed rule changes them, and
    /// this expectation with it. That a healthy basis is refused is the finding of other
    /// tests (`SparseLUFindingTests`), red there.
    @Test func howOftenABasisWithOneScaledColumnIsCalledSingular() {
        let family = randomSparseFamily()
        #expect(family.count == 40)
        var chosen: [(lp: CompiledLP, basic: [Int32], column: Int, label: String)] = []
        for (label, seed, lp, basic) in family {
            #expect(denseSolves(basic, lp), "\(label): the basis is not invertible as it stands")
            let start = Int(seed % UInt64(lp.m))
            guard let position = (0..<lp.m).map({ (start + $0) % lp.m }).first(where: { Int(basic[$0]) < lp.n }) else {
                print("LU-06.4 table | \(label) has no structural column and is left out")
                continue
            }
            chosen.append((lp, basic, Int(basic[position]), label))
        }
        var structuralTotal = 0
        for (lp, basic, _, _) in chosen { structuralTotal += basic.filter { Int($0) < lp.n }.count }
        let scalings: [(name: String, factor: Double)] = [
            ("unscaled", 1), ("1e+6", 1e6), ("1e+9", 1e9), ("1e+12", 1e12), ("1e+15", 1e15),
            ("1e-6", 1e-6), ("1e-9", 1e-9), ("1e-12", 1e-12), ("1e-15", 1e-15),
        ]
        var lines: [String] = []
        for (name, factor) in scalings {
            var dense = PathTally()
            var sparse = PathTally()
            var both = 0
            var denseAlone = 0
            var sparseAlone = 0
            for (lp, basic, column, label) in chosen {
                let scaled = factor == 1 ? lp : scalingColumn(column, of: lp, by: factor)
                let denseSays = denseReport(basic, scaled)
                let sparseSays = thrownReport(basic: basic, lp: scaled)
                if let denseSays {
                    dense.add(basic, lp: scaled, column: column, first: denseSays) { denseReport($0, scaled) }
                }
                if let sparseSays {
                    #expect(!sparseSays.positions.isEmpty && sparseSays.positions.count == sparseSays.rows.count, "\(label), \(name): \(sparseSays)")
                    sparse.add(basic, lp: scaled, column: column, first: sparseSays) { thrownReport(basic: $0, lp: scaled) }
                }
                switch (denseSays != nil, sparseSays != nil) {
                case (true, true): both += 1
                case (true, false): denseAlone += 1
                case (false, true): sparseAlone += 1
                case (false, false): break
                }
                if let sparseSays, denseSays == nil {
                    let first = engineRepair(basic, lp: scaled, positions: sparseSays.positions, rows: sparseSays.rows)
                    let out = sparseSays.positions.map { "\(columnName(basic[Int($0)], lp)) for \(columnName(first[Int($0)], lp))" }
                    print("LU-06.4 sparse alone | \(name), \(label), scaled x\(column): put out \(out.prefix(6).joined(separator: ", "))\(out.count > 6 ? " and \(out.count - 6) more" : "")")
                }
            }
            lines.append(
                "\(name): singular for dense \(dense.refused), sparse \(sparse.refused) of \(chosen.count) (both \(both), dense alone \(denseAlone), sparse alone \(sparseAlone)); "
                    + "positions reported dense \(dense.positions), sparse \(sparse.positions); "
                    + "engine: structural columns lost dense \(dense.lost), sparse \(sparse.lost) of \(structuralTotal); "
                    + "scaled column put out dense \(dense.scaledOut), sparse \(sparse.scaledOut); "
                    + "fell back to all-logical dense \(dense.allLogical), sparse \(sparse.allLogical)")
        }
        for line in lines { print("LU-06.4 table | \"\(line)\",") }
        let none = "(both 0, dense alone 0, sparse alone 0); positions reported dense 0, sparse 0; engine: structural columns lost dense 0, sparse 0 of 1690; scaled column put out dense 0, sparse 0; fell back to all-logical dense 0, sparse 0"
        let measured: [String] = [
            "unscaled: singular for dense 0, sparse 0 of 40 \(none)",
            "1e+6: singular for dense 0, sparse 0 of 40 \(none)",
            "1e+9: singular for dense 0, sparse 0 of 40 \(none)",
            "1e+12: singular for dense 40, sparse 40 of 40 (both 40, dense alone 0, sparse alone 0); positions reported dense 3240, sparse 3238; engine: structural columns lost dense 1689, sparse 1690 of 1690; scaled column put out dense 39, sparse 40; fell back to all-logical dense 33, sparse 40",
            "1e+15: singular for dense 40, sparse 40 of 40 (both 40, dense alone 0, sparse alone 0); positions reported dense 3240, sparse 3240; engine: structural columns lost dense 1690, sparse 1690 of 1690; scaled column put out dense 40, sparse 40; fell back to all-logical dense 34, sparse 40",
            "1e-6: singular for dense 0, sparse 0 of 40 \(none)",
            "1e-9: singular for dense 0, sparse 0 of 40 \(none)",
            "1e-12: singular for dense 40, sparse 40 of 40 (both 40, dense alone 0, sparse alone 0); positions reported dense 40, sparse 40; engine: structural columns lost dense 40, sparse 40 of 1690; scaled column put out dense 40, sparse 40; fell back to all-logical dense 0, sparse 0",
            "1e-15: singular for dense 40, sparse 40 of 40 (both 40, dense alone 0, sparse alone 0); positions reported dense 40, sparse 40; engine: structural columns lost dense 40, sparse 40 of 1690; scaled column put out dense 40, sparse 40; fell back to all-logical dense 0, sparse 0",
        ]
        #expect(lines == measured)
    }

    /// The rows the reviews add to that table: G2 of LU-05, diag(1e12, −1) (point (i) of the
    /// step: the dense factorization beside the sparse one); the big-M basis
    /// [[−1, 1e12], [0, 1]] of the review of LU-05.1 and its transpose; [[1, 2e6], [2e-6, 1]]
    /// of the review of group LU-04. For each: whether `dgesv` solves it (`denseSolves`; the
    /// transpose it does not, to a residual of 1e-6), what `DenseLUBasis` and `SparseLU` say,
    /// and what the engine's repair would make of the report (`engineRepair` once, then
    /// `engineRefactorize` to its end): which column is put out for which logical. As
    /// measured on 2026-12-22: a record, as the table above.
    @Test func whatEachFactorizationSaysOfTheBasesOfTheReviews() {
        func beside(_ column: [Double], _ basic: [Int32]) -> (lp: CompiledLP, basic: [Int32]) {
            let entries = column.enumerated().filter { $0.element != 0 }.map { (row: $0.offset, col: 0, value: $0.element) }
            let lp = CompiledLP(a: SparseCSC.fromTriplets(rows: 2, cols: 1, entries), c: [0], xl: [0], xu: [inf], rl: [0, 0], ru: [1, 1])
            return (lp, basic)
        }
        let cases: [(label: String, problem: (lp: CompiledLP, basic: [Int32]))] = [
            ("G2 diag(1e12, -1)", beside([1e12, 0], [0, 2])),
            ("big-M [[-1, 1e12], [0, 1]]", beside([1e12, 1], [1, 0])),
            ("big-M transposed [[-1, 0], [1e12, 1]]", basisProblem(of: [[-1, 0], [1e12, 1]])),
            ("[[1, 2e6], [2e-6, 1]]", basisProblem(of: [[1, 2e6], [2e-6, 1]])),
        ]
        var lines: [String] = []
        for (label, (lp, basic)) in cases {
            let judged = denseSolves(basic, lp) ? "dgesv solves it" : "dgesv does not solve it"
            func words(_ report: (positions: [Int32], rows: [Int32])?, _ next: ([Int32]) -> (positions: [Int32], rows: [Int32])?) -> String {
                guard let report else { return "factors" }
                let first = engineRepair(basic, lp: lp, positions: report.positions, rows: report.rows)
                let end = engineRefactorize(basic, lp: lp, first: report, report: next)
                return "singular, positions \(report.positions) rows \(report.rows), repaired to \(columnNames(first, lp)), in the end \(columnNames(end.basis, lp)) after \(end.repairs) repair(s)\(end.allLogical ? " and the fall back" : "")"
            }
            let dense = words(denseReport(basic, lp)) { denseReport($0, lp) }
            let sparse = words(thrownReport(basic: basic, lp: lp)) { thrownReport(basic: $0, lp: lp) }
            lines.append("\(label), basis \(columnNames(basic, lp)), \(judged): dense \(dense) | sparse \(sparse)")
        }
        for line in lines { print("LU-06.4 reviews | \"\(line)\",") }
        let fallBack = "in the end [s0, s1] after 4 repair(s) and the fall back"
        let measured: [String] = [
            "G2 diag(1e12, -1), basis [x0, s1], dgesv solves it: dense singular, positions [1] rows [1], repaired to [x0, s0], \(fallBack) | sparse singular, positions [1] rows [1], repaired to [x0, s0], \(fallBack)",
            "big-M [[-1, 1e12], [0, 1]], basis [s0, x0], dgesv solves it: dense factors | sparse singular, positions [0] rows [1], repaired to [s1, x0], \(fallBack)",
            "big-M transposed [[-1, 0], [1e12, 1]], basis [x0, x1], dgesv does not solve it: dense singular, positions [1] rows [0], repaired to [x0, s0], \(fallBack) | sparse singular, positions [1] rows [0], repaired to [x0, s0], \(fallBack)",
            "[[1, 2e6], [2e-6, 1]], basis [x0, x1], dgesv solves it: dense factors | sparse singular, positions [0] rows [1], repaired to [s1, x1], in the end [s1, x1] after 1 repair(s)",
        ]
        #expect(lines == measured)
    }
}

// MARK: - LU-06.5: no false alarm

/// An m × m matrix that is strictly diagonally dominant by columns: an entry off the diagonal is
/// there with probability `density`, uniform in [−1, 1]; the diagonal entry of a column has a
/// random sign and the magnitude 1 plus the sum of the magnitudes of the others of its column.
/// Such a matrix is nonsingular, and the 1-norm of its inverse is at most 1 (one over the
/// margin), so it is well conditioned whatever the seed draws.
private func diagonallyDominant(order m: Int, density: Double, seed: UInt64) -> [[Double]] {
    var rng = SeededGenerator(seed: seed)
    var dense = [[Double]](repeating: [Double](repeating: 0, count: m), count: m)
    for j in 0..<m {
        var others = 0.0
        for i in 0..<m where i != j && rng.chance(density) {
            dense[i][j] = rng.uniform(in: -1...1)
            others += abs(dense[i][j])
        }
        dense[j][j] = rng.chance(0.5) ? 1 + others : -(1 + others)
    }
    return dense
}

extension SparseLUTests {
    // MARK: LU-06.5

    /// Row LU-06.5, no false alarm: the 40 bases of `randomSparseFamily()` (the matrices of
    /// LU-04) and 20 bases of order 50 that are diagonally dominant by columns
    /// (`diagonallyDominant`, every column structural, seeds 6500 to 6519, densities 0.02 to 1)
    /// factor at the default threshold and tolerances: the initializer throws nothing.
    @Test func aWellConditionedBasisNeverThrows() {
        var cases = randomSparseFamily().map { (label: $0.label, lp: $0.lp, basic: $0.basic) }
        let densities = [0.02, 0.05, 0.1, 0.3, 1.0]
        for k in 0..<20 {
            let seed = UInt64(6500 + k)
            let density = densities[k % densities.count]
            let (lp, basic) = basisProblem(of: diagonallyDominant(order: 50, density: density, seed: seed))
            cases.append(("diagonally dominant, seed \(seed) m=50 density=\(density)", lp, basic))
        }
        #expect(cases.count == 60)
        for (label, lp, basic) in cases {
            do {
                _ = try SparseLU(basic: basic, lp: lp)
            } catch {
                Issue.record("\(label): \(error)")
            }
        }
    }
}
