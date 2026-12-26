// Review of group LU-01 (the active matrix of the sparse LU factorization, built from a basis),
// the whole group. `ReviewLU01FindingTests`: one test per finding, red while the finding stands.
// `ReviewLU01ConfirmationTests`: what the review checked and found sound that `SparseLUTests`
// does not pin, and the tests that kill the mutants the group's suite let pass.

import Foundation
import Testing
import ZTronLPCore
@testable import ZTronLPNumerics
import ZTronLPTestSupport

private typealias ReviewWorkspace = SparseLU.Workspace

// MARK: - Findings

@Suite struct ReviewLU01FindingTests {
    /// Finding 1 (low, wording of the specification): row LU-01.2 says "for every entry of that
    /// column of `lp.a`", and a zero that `SparseCSC.init` stores is an entry of that column. The
    /// code leaves it out (rightly: a zero in the active matrix would be the pivot of a position
    /// singleton in LU-02.3, which E8 (d) of `SparseLUElimination.lean` forbids), and row LU-01.4
    /// counts "nonzeros". Fails while the row's sentence stands: 1 issue.
    @Test func rowLU012SaysEveryEntryWhereTheCodeTakesTheNonzeros() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent()
        let spec = try String(contentsOf: root.appendingPathComponent("SPECIFICATION-v0.2.md"), encoding: .utf8)
        let row = spec.split(separator: "\n").first { $0.hasPrefix("| LU-01.2 |") }
        #expect(row != nil, "row LU-01.2 not found")
        #expect(row?.contains("for every entry of that column of `lp.a`") == false,
                "LU-01.2 says every entry; the code (and LU-01.4) take the nonzero entries only")
    }
}

// MARK: - Confirmations

@Suite struct ReviewLU01ConfirmationTests {
    /// Random bases of random matrices of my own (stored zeros of both signs, tiny values,
    /// empty columns, n = 0, m = 1), every mix of structural and logical columns, columns named
    /// twice or more, in any order: rows, position lists, counts, `largest` and the dense
    /// matrix against `basisMatrix`, exactly.
    @Test func everyBasisOfARandomMatrixIsTheBasisMatrix() {
        var rng = SeededGenerator(seed: 2026_1222)
        var checked = 0
        var repeated = 0
        var storedZeros = 0
        for (m, n, density) in [(1, 0, 0.0), (1, 1, 1.0), (1, 2, 0.5), (2, 3, 0.7), (3, 0, 0.0), (5, 9, 0.4), (17, 23, 0.25),
                                (40, 12, 0.1), (60, 90, 0.05)] {
            for _ in 0..<6 {
                let lp = randomZeroStoringLP(rows: m, cols: n, density: density, &rng)
                storedZeros += lp.a.values.count { $0 == 0 }
                let basic = (0..<m).map { _ in Int32(rng.integer(in: 0...(n + m - 1))) }
                if Set(basic).count < basic.count { repeated += 1 }
                expectIsTheBasisMatrix(ReviewWorkspace(basic: basic, lp: lp), basic: basic, lp: lp, "m=\(m) n=\(n) \(basic)")
                checked += 1
            }
        }
        #expect(checked == 54)
        #expect(repeated > 10, "bases that name a column twice")
        #expect(storedZeros > 10, "stored zeros")
    }

    /// 1 × 1: a structural entry, the logical column, and an empty structural column.
    @Test func oneByOne() {
        let lp = CompiledLP(
            a: SparseCSC(rows: 1, cols: 2, colStart: [0, 1, 1], rowIndex: [0], values: [-5]), c: [0, 0],
            xl: [0, 0], xu: [inf, inf], rl: [0], ru: [1])
        let structural = ReviewWorkspace(basic: [0], lp: lp)
        #expect(structural.rows.map { $0.map(\.value) } == [[-5]] && structural.largest == 5)
        let logical = ReviewWorkspace(basic: [2], lp: lp)
        #expect(logical.rows.map { $0.map(\.value) } == [[-1]] && logical.positionRows == [[0]] && logical.largest == 1)
        let empty = ReviewWorkspace(basic: [1], lp: lp)
        #expect(empty.rows.map(\.count) == [0] && empty.positionRows == [[]])
        #expect(empty.rowCount == [0] && empty.colCount == [0] && empty.largest == 0)
        #expect(empty.denseMatrix() == [[0]])
    }

    /// Open choice 5: a NaN is kept as an entry and counted, and `largest` passes over it
    /// wherever it stands (`max(x, NaN)` is x, and `largest` starts at 0, never NaN); an
    /// infinity makes `largest` infinite. Neither reaches a basis of the package's readers:
    /// `compile`, the MPS and the LP readers refuse a coefficient that is not finite.
    @Test func aNaNIsPassedOverAndAnInfinityIsTheLargest() {
        for values: [Double] in [[.nan, 2, -7], [2, .nan, -7], [2, -7, .nan]] {
            let lp = CompiledLP(
                a: SparseCSC(rows: 2, cols: 2, colStart: [0, 2, 3], rowIndex: [0, 1, 1], values: values), c: [0, 0],
                xl: [0, 0], xu: [inf, inf], rl: [0, 0], ru: [1, 1])
            let workspace = ReviewWorkspace(basic: [0, 1], lp: lp)
            #expect(workspace.largest == 7, "\(values)")
            #expect(workspace.rowCount == [1, 2] && workspace.colCount == [2, 1], "\(values)")
            #expect(workspace.rows.flatMap { $0 }.count { $0.value.isNaN } == 1, "\(values)")
        }
        let lp = CompiledLP(
            a: SparseCSC(rows: 2, cols: 2, colStart: [0, 1, 2], rowIndex: [0, 1], values: [-.infinity, 3]), c: [0, 0],
            xl: [0, 0], xu: [inf, inf], rl: [0, 0], ru: [1, 1])
        #expect(ReviewWorkspace(basic: [0, 1], lp: lp).largest == .infinity)
    }

    /// What `SparseCSC.init` allows and the package's own matrices never hold (`fromTriplets`
    /// merges and sorts; `compile` sorts and merges through the expression; presolve and
    /// scaling copy a column in order): a repeated row inside a column is two entries in the
    /// same (row, position), counted twice, and the dense matrix adds them as `SparseCSC.multiply`
    /// does; rows stored out of order in a column leave `rows[i]` ascending and `positionRows[p]`
    /// in storage order. Pinned so that LU-02 knows what it is handed.
    @Test func aRepeatedOrUnsortedRowOfACSCColumnIsCopiedAsStored() {
        let repeated = CompiledLP(
            a: SparseCSC(rows: 2, cols: 2, colStart: [0, 3, 4], rowIndex: [0, 0, 1, 1], values: [2, 3, 4, 6]), c: [0, 0],
            xl: [0, 0], xu: [inf, inf], rl: [0, 0], ru: [1, 1])
        let w = ReviewWorkspace(basic: [0, 1], lp: repeated)
        #expect(w.rows[0].map(\.position) == [0, 0] && w.positionRows[0] == [0, 0, 1])
        #expect(w.rowCount == [2, 2] && w.colCount == [3, 1])
        #expect(w.denseMatrix() == [[5, 0], [4, 6]])
        #expect(w.denseMatrix()[0][0] == repeated.a.multiply([1, 0])[0])
        let unsorted = CompiledLP(
            a: SparseCSC(rows: 3, cols: 1, colStart: [0, 3], rowIndex: [2, 0, 1], values: [1, 2, 3]), c: [0],
            xl: [0], xu: [inf], rl: [0, 0, 0], ru: [1, 1, 1])
        let u = ReviewWorkspace(basic: [3, 0, 2], lp: unsorted)
        #expect(u.positionRows == [[2], [2, 0, 1], [1]])
        #expect(u.rows.map { $0.map(\.position) } == [[1], [1, 2], [0, 1]])
    }

    /// Open choice 8 and the index out of range: a basis shorter or longer than m, a negative
    /// index and the index n + m stop the process; none builds a wrong matrix.
    @Test func aBasisShorterThanMStops() async {
        await #expect(processExitsWith: .failure) {
            _ = SparseLU.Workspace(basic: [0], lp: matrixLP(rows: 3, density: 0.5, seed: 1))
        }
    }

    @Test func aBasisLongerThanMStops() async {
        await #expect(processExitsWith: .failure) {
            _ = SparseLU.Workspace(basic: [0, 1, 2, 3], lp: matrixLP(rows: 3, density: 0.5, seed: 1))
        }
    }

    @Test func aNegativeIndexStops() async {
        await #expect(processExitsWith: .failure) {
            _ = SparseLU.Workspace(basic: [0, -1, 2], lp: matrixLP(rows: 3, density: 0.5, seed: 1))
        }
    }

    @Test func theIndexNPlusMStops() async {
        await #expect(processExitsWith: .failure) {
            let lp = matrixLP(rows: 3, density: 0.5, seed: 1)
            _ = SparseLU.Workspace(basic: [0, 1, Int32(lp.n + lp.m)], lp: lp)
        }
    }

    /// The cost of building (debug): an all-logical basis of 20,000 and of 40,000 rows, and an
    /// all-structural basis of 1,000 and 2,000 columns with 30 % of their rows filled. The
    /// clock is printed, not asserted (the machine is shared); the counts are asserted.
    @Test func buildingIsLinearInTheEntries() {
        let clock = ContinuousClock()
        var report: [String] = []
        for m in [20_000, 40_000] {
            let lp = CompiledLP(
                a: SparseCSC(rows: m, cols: 0), c: [], xl: [], xu: [], rl: [Double](repeating: 0, count: m),
                ru: [Double](repeating: 1, count: m))
            let basic = (0..<m).map { Int32($0) }
            var workspace: ReviewWorkspace?
            let time = clock.measure { workspace = ReviewWorkspace(basic: basic, lp: lp) }
            #expect(workspace?.rowCount.reduce(0, +) == m)
            report.append("all logical m=\(m): \(time)")
        }
        var rng = SeededGenerator(seed: 5)
        for m in [1_000, 2_000] {
            let lp = randomZeroStoringLP(rows: m, cols: m, density: 0.3, &rng, zeros: false)
            let basic = (0..<m).map { Int32($0) }
            var workspace: ReviewWorkspace?
            let time = clock.measure { workspace = ReviewWorkspace(basic: basic, lp: lp) }
            #expect(workspace?.rowCount.reduce(0, +) == lp.a.nnz)
            #expect(workspace?.colCount.reduce(0, +) == lp.a.nnz)
            report.append("structural m=\(m) nnz=\(lp.a.nnz): \(time)")
        }
        print("ReviewLU01 cost: " + report.joined(separator: "; "))
    }
}

// MARK: - Helpers

/// A random m × n matrix built with `SparseCSC.init` (rows ascending, unique): each place is
/// filled with probability `density`; a filled place holds 0, −0, 1e-300 or a value in ±[0.5, 9].
private func randomZeroStoringLP(
    rows m: Int, cols n: Int, density: Double, _ rng: inout SeededGenerator, zeros: Bool = true
) -> CompiledLP {
    var colStart = [0]
    var rowIndex: [Int32] = []
    var values: [Double] = []
    for _ in 0..<n {
        for i in 0..<m where rng.chance(density) {
            rowIndex.append(Int32(i))
            let kind = zeros ? rng.integer(in: 0...9) : 9
            switch kind {
            case 0: values.append(0)
            case 1: values.append(-0.0)
            case 2: values.append(1e-300)
            default: values.append((rng.chance(0.5) ? 1 : -1) * rng.uniform(in: 0.5...9))
            }
        }
        colStart.append(values.count)
    }
    return CompiledLP(
        a: SparseCSC(rows: Int32(m), cols: Int32(n), colStart: colStart, rowIndex: rowIndex, values: values),
        c: [Double](repeating: 0, count: n), xl: [Double](repeating: 0, count: n),
        xu: [Double](repeating: inf, count: n), rl: [Double](repeating: 0, count: m),
        ru: [Double](repeating: 1, count: m))
}

/// The workspace against `basisMatrix`, exactly: row i is the nonzeros of row i of B by
/// ascending position with their values and signs, position p lists the rows of the nonzeros
/// of column p ascending, the counts are the lengths and the nonzeros, `largest` is the largest
/// magnitude, the dense matrix is B.
private func expectIsTheBasisMatrix(
    _ w: ReviewWorkspace, basic: [Int32], lp: CompiledLP, _ label: String,
    sourceLocation: SourceLocation = #_sourceLocation
) {
    let b = basisMatrix(basic, lp)
    let m = lp.m
    guard w.m == m, w.rows.count == m, w.positionRows.count == m, w.rowCount.count == m, w.colCount.count == m else {
        Issue.record("\(label): sizes", sourceLocation: sourceLocation)
        return
    }
    var largest = 0.0
    for i in 0..<m {
        let positions = (0..<m).filter { b[i, $0] != 0 }
        #expect(w.rows[i].map { Int($0.position) } == positions, "\(label): row \(i)", sourceLocation: sourceLocation)
        #expect(w.rows[i].map { $0.value.bitPattern } == positions.map { b[i, $0].bitPattern },
                "\(label): values of row \(i)", sourceLocation: sourceLocation)
        #expect(w.rowCount[i] == positions.count, "\(label): rowCount \(i)", sourceLocation: sourceLocation)
        for p in positions { largest = max(largest, abs(b[i, p])) }
    }
    for p in 0..<m {
        let rows = (0..<m).filter { b[$0, p] != 0 }
        #expect(w.positionRows[p].map { Int($0) } == rows, "\(label): position \(p)", sourceLocation: sourceLocation)
        #expect(w.colCount[p] == rows.count, "\(label): colCount \(p)", sourceLocation: sourceLocation)
    }
    #expect(w.largest == largest, "\(label): largest", sourceLocation: sourceLocation)
    let dense = w.denseMatrix()
    #expect(dense == (0..<m).map { i in (0..<m).map { b[i, $0] } }, "\(label): dense", sourceLocation: sourceLocation)
}
