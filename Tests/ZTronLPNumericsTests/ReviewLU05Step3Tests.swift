// Review of step LU-05.3 (`SparseLU.ftran`), this step alone. The first suite holds one bare
// test per finding, red while the finding stands; the second holds what was checked and found
// sound and the tests of the group do not pin.
//
// The basis matrix is built here, by this file's own code, from `basic` and the columns of the
// problem, and the reference is a solution known in advance (whole numbers, B·x exact) or this
// file's own dense elimination: nothing is shared with the initializer or `denseSolve`.

import Foundation
import Testing
import ZTronLPCore
@testable import ZTronLPNumerics
import ZTronLPTestSupport

/// The columns `basic` of [A −I] as dense rows. Entries that name one place add up.
private func ownBasis(_ basic: [Int32], _ lp: CompiledLP) -> [[Double]] {
    var b = [[Double]](repeating: [Double](repeating: 0, count: basic.count), count: lp.m)
    for p in basic.indices {
        let j = Int(basic[p])
        guard j < lp.n else {
            b[j - lp.n][p] += -1
            continue
        }
        for k in lp.a.colStart[j]..<lp.a.colStart[j + 1] { b[Int(lp.a.rowIndex[k])][p] += lp.a.values[k] }
    }
    return b
}

private func ownProduct(_ b: [[Double]], _ x: [Double]) -> [Double] {
    b.map { row in
        var sum = 0.0
        for p in row.indices where row[p] != 0 { sum += row[p] * x[p] }
        return sum
    }
}

/// Gaussian elimination on the largest entry of the column, on dense rows. For a nonsingular B.
private func ownSolve(_ matrix: [[Double]], _ rhs: [Double]) -> [Double] {
    var b = matrix
    var y = rhs
    let m = y.count
    for c in 0..<m {
        var best = c
        for i in c..<m where abs(b[i][c]) > abs(b[best][c]) { best = i }
        b.swapAt(c, best)
        y.swapAt(c, best)
        let pivotRow = b[c]
        for i in (c + 1)..<max(m, c + 1) where b[i][c] != 0 {
            let f = b[i][c] / pivotRow[c]
            for q in c..<m where pivotRow[q] != 0 { b[i][q] -= f * pivotRow[q] }
            y[i] -= f * y[c]
        }
    }
    var x = [Double](repeating: 0, count: m)
    for c in (0..<m).reversed() {
        var r = y[c]
        for q in (c + 1)..<max(m, c + 1) where b[c][q] != 0 { r -= b[c][q] * x[q] }
        x[c] = r / b[c][c]
    }
    return x
}

/// A basis of whole numbers as the simplex meets them: about a third of its columns are
/// logical, a part has a triangular order (singleton pivots of both kinds), a block of
/// `nucleus` rows has neither. Rows, basis positions and the numbers of the columns in A are
/// shuffled apart, and A has columns outside the basis.
private func lpLikeBasis(m: Int, nucleus: Int, _ rng: inout SeededGenerator) -> (lp: CompiledLP, basic: [Int32]) {
    // columns[s] is the column of place s: (row place, value); −1 alone marks a logical.
    var columns = [[(Int, Double)]](repeating: [], count: m)
    func small(_ rng: inout SeededGenerator) -> Double {
        let size = Double(rng.integer(in: 1...3))
        return rng.chance(0.5) ? size : -size
    }
    let start = (m - nucleus) / 2
    let end = start + nucleus
    for s in 0..<m {
        if s >= start && s < end {
            // Entries in the block, with its diagonal above the sum of the others of the column.
            var sum = 0.0
            for i in start..<end where i != s && rng.chance(nucleus > 8 ? 0.3 : 0.7) {
                let v = small(&rng)
                sum += abs(v)
                columns[s].append((i, v))
            }
            columns[s].append((s, rng.chance(0.5) ? sum + 1 : -sum - 1))
            for i in 0..<start where rng.chance(0.1) { columns[s].append((i, small(&rng))) }
        } else if rng.chance(0.35) {
            columns[s].append((s, -1))
        } else {
            columns[s].append((s, rng.chance(0.5) ? 1 : -1))
            // At most two more, in rows of earlier places: an upper triangular frame.
            for _ in 0..<2 where s > 0 && rng.chance(0.6) {
                let i = rng.integer(in: 0...(s - 1))
                if !columns[s].contains(where: { $0.0 == i }) { columns[s].append((i, small(&rng))) }
            }
        }
    }
    let rowOf = Array(0..<m).shuffled(using: &rng)
    let placeAt = Array(0..<m).shuffled(using: &rng)
    let structural = (0..<m).filter { !(columns[$0].count == 1 && columns[$0][0].1 == -1) }
    let n = structural.count + 5
    let numbers = Array(0..<n).shuffled(using: &rng)
    var entries: [(row: Int, col: Int, value: Double)] = []
    var columnOf = [Int32](repeating: 0, count: m)
    for s in 0..<m { columnOf[s] = Int32(n + rowOf[s]) }
    for (k, s) in structural.enumerated() {
        columnOf[s] = Int32(numbers[k])
        for (i, v) in columns[s] { entries.append((rowOf[i], numbers[k], v)) }
    }
    for k in structural.count..<n { entries.append((rng.integer(in: 0...(m - 1)), numbers[k], 7)) }
    return (problem(rows: m, cols: n, entries), placeAt.map { columnOf[$0] })
}

private func problem(rows m: Int, cols n: Int, _ entries: [(row: Int, col: Int, value: Double)]) -> CompiledLP {
    CompiledLP(
        a: SparseCSC.fromTriplets(rows: m, cols: n, entries), c: [Double](repeating: 0, count: n),
        xl: [Double](repeating: 0, count: n), xu: [Double](repeating: .infinity, count: n),
        rl: [Double](repeating: 0, count: m), ru: [Double](repeating: 1, count: m))
}

private func largest(_ x: [Double]) -> Double { x.reduce(0) { max($0, abs($1)) } }

private func apart(_ x: [Double], _ y: [Double]) -> Double {
    guard x.count == y.count, x.allSatisfy(\.isFinite) else { return .infinity }
    return zip(x, y).reduce(0) { max($0, abs($1.0 - $1.1)) }
}

@Suite struct ReviewLU05Step3FindingTests {
    /// The comment of `ftran` gives as the reason for its second vector that "a row and a
    /// position with the same index belong to different pivots". They may belong to one pivot:
    /// in the all-logical basis in order all m do (`theRowAndThePositionOfAPivotCanBeEqual`
    /// below). True is that they need not belong to the same pivot.
    @Test func theCommentOfFtranSaysARowAndAPositionOfOneIndexBelongToDifferentPivots() throws {
        let source = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Sources/ZTronLPNumerics/SparseLU.swift")
        let text = try String(contentsOf: source, encoding: .utf8)
            .replacingOccurrences(of: "\n    /// ", with: " ")
        let stands = text.contains("a row and a position with the same index belong to different pivots")
        #expect(!stands, "the sentence stands in SparseLU.swift")
    }
}

@Suite struct ReviewLU05Step3ConfirmationTests {
    /// 200 bases with rows and positions shuffled apart: the entry of each column stands at
    /// its basis position. Whole-number solutions, so B·x is exact and the reference has no
    /// error; up to order 30 this file's dense elimination says the same for a right-hand side
    /// that is not whole.
    @Test func twoHundredShuffledBasesGiveTheKnownSolutionByPosition() {
        var rng = SeededGenerator(seed: 53_001)
        var worst = 0.0
        var worstDense = 0.0
        var worstEntry = 0.0
        var offDiagonal = 0
        var pivots = 0
        var etas = 0
        var withLogicals = 0
        for k in 0..<200 {
            let m = 3 + k % 58
            let (lp, basic) = lpLikeBasis(m: m, nucleus: min(m, 3 + k % 13), &rng)
            let b = ownBasis(basic, lp)
            guard let lu = try? SparseLU(basic: basic, lp: lp) else {
                Issue.record("basis \(k), m = \(m): the initializer threw")
                continue
            }
            pivots += m
            offDiagonal += lu.pivots.count { $0.row != $0.position }
            etas += lu.etas.count { !$0.rows.isEmpty }
            if basic.contains(where: { Int($0) >= lp.n }) { withLogicals += 1 }
            let known = (0..<m).map { _ in Double(rng.integer(in: -9...9)) }
            var x = ownProduct(b, known)
            lu.ftran(&x)
            let miss = apart(x, known) / max(1, largest(known))
            #expect(miss <= 1e-11, "basis \(k), m = \(m): misses the known solution by \(miss)")
            worst = max(worst, miss)
            guard m <= 30 else { continue }
            let rhs = (0..<m).map { _ in rng.uniform(in: -5...5) }
            let reference = ownSolve(b, rhs)
            x = rhs
            lu.ftran(&x)
            let denseMiss = apart(x, reference) / largest(reference)
            #expect(denseMiss <= 1e-11, "basis \(k), m = \(m): misses the dense solve by \(denseMiss)")
            worstDense = max(worstDense, denseMiss)
            for (a, r) in zip(x, reference) where abs(r) > 1e-6 * largest(reference) {
                worstEntry = max(worstEntry, abs(a - r) / abs(r))
            }
        }
        #expect(offDiagonal * 10 > pivots * 8, "the family does not separate rows from positions")
        #expect(etas > 200 && withLogicals > 150, "the family has too few etas (\(etas)) or bases with logicals (\(withLogicals))")
        print("LU-05.3 review: largest miss \(worst) (known), \(worstDense) (dense), \(worstEntry) per entry; \(offDiagonal) of \(pivots) pivots off the diagonal; \(etas) etas; \(withLogicals) with logicals")
    }

    /// Two columns of the basis exchanged: the same two entries of x are exchanged, and the
    /// others stay (to the rounding: the pivots may come in another order).
    @Test func exchangingTwoPositionsExchangesTwoEntries() {
        var rng = SeededGenerator(seed: 53_002)
        for k in 0..<40 {
            let m = 5 + k
            let (lp, basic) = lpLikeBasis(m: m, nucleus: 4, &rng)
            let known = (0..<m).map { Double($0 + 1) }
            let rhs = ownProduct(ownBasis(basic, lp), known)
            let p = rng.integer(in: 0...(m - 1))
            let q = (p + rng.integer(in: 1...(m - 1))) % m
            var exchanged = basic
            exchanged.swapAt(p, q)
            var expected = known
            expected.swapAt(p, q)
            var x = rhs
            var y = rhs
            guard let lu = try? SparseLU(basic: basic, lp: lp), let other = try? SparseLU(basic: exchanged, lp: lp) else {
                Issue.record("m = \(m): the initializer threw")
                continue
            }
            lu.ftran(&x)
            other.ftran(&y)
            #expect(apart(x, known) <= 1e-10 * Double(m), "m = \(m)")
            #expect(apart(y, expected) <= 1e-10 * Double(m), "m = \(m), positions \(p) and \(q) exchanged")
        }
    }

    /// Only a pivot of value zero is skipped: one the initializer accepts is divided by,
    /// however small. diag(1, 1e-10) and a pivot of 2e-11 with an entry of 1 in its column.
    @Test func aSmallPivotIsNotSkipped() throws {
        let diagonal = problem(rows: 2, cols: 2, [(0, 1, 1), (1, 0, 1e-10)])
        var x: [Double] = [3, 5e-10]
        try SparseLU(basic: [0, 1], lp: diagonal).ftran(&x)
        #expect(apart(x, [5, 3]) <= 1e-14)
        // Row 0 is 2e-11 · x0, row 1 is x0 + x1.
        let lower = problem(rows: 2, cols: 2, [(0, 0, 2e-11), (1, 0, 1), (1, 1, 1)])
        var y: [Double] = [6e-11, 4]
        try SparseLU(basic: [0, 1], lp: lower).ftran(&y)
        #expect(apart(y, [3, 1]) <= 1e-14)
    }

    /// Every entry of a U row counts, however small: [[1, 1e-13], [0, 1]] with x = (2, 1e13).
    @Test func aSmallEntryOfAURowCounts() throws {
        let lp = problem(rows: 2, cols: 2, [(0, 0, 1), (0, 1, 1e-13), (1, 1, 1)])
        var x: [Double] = [3, 1e13]
        try SparseLU(basic: [0, 1], lp: lp).ftran(&x)
        #expect(apart(x, [2, 1e13]) <= 1e-12)
    }

    /// What the finding's sentence denies: all-logical in order, each pivot stands in the row
    /// and the position of one index. The result is the right-hand side negated.
    @Test func theRowAndThePositionOfAPivotCanBeEqual() throws {
        let lp = problem(rows: 6, cols: 1, [(0, 0, 1)])
        let lu = try SparseLU(basic: (1...6).map { Int32($0) }, lp: lp)
        #expect(lu.pivots.count == 6 && lu.pivots.allSatisfy { $0.row == $0.position })
        var x: [Double] = [1, 2, 3, 4, 5, 6]
        lu.ftran(&x)
        #expect(x == [-1, -2, -3, -4, -5, -6])
    }

    /// Two calls give the same bits, two factorizations of one basis too, and the caller's
    /// other copy of the right-hand side is not touched by the exchange of the vectors.
    @Test func theSolveRepeatsBitForBitAndLeavesCopiesAlone() throws {
        var rng = SeededGenerator(seed: 53_003)
        for k in 0..<20 {
            let m = 20 + k
            let (lp, basic) = lpLikeBasis(m: m, nucleus: 12, &rng)
            let rhs = (0..<m).map { _ in rng.uniform(in: -5...5) }
            let kept = rhs.map(\.bitPattern)
            let lu = try SparseLU(basic: basic, lp: lp)
            var first = rhs
            var second = rhs
            var third = rhs
            lu.ftran(&first)
            lu.ftran(&second)
            try SparseLU(basic: basic, lp: lp).ftran(&third)
            #expect(first.map(\.bitPattern) == second.map(\.bitPattern), "m = \(m)")
            #expect(first.map(\.bitPattern) == third.map(\.bitPattern), "m = \(m)")
            #expect(rhs.map(\.bitPattern) == kept, "m = \(m)")
        }
    }

    /// Through the initializer: a right-hand side that is not finite, in any row, traps
    /// nothing, keeps its length and is not hidden.
    @Test func aRightHandSideThatIsNotFiniteSpreadsWithoutATrap() throws {
        var rng = SeededGenerator(seed: 53_004)
        let (lp, basic) = lpLikeBasis(m: 25, nucleus: 10, &rng)
        let lu = try SparseLU(basic: basic, lp: lp)
        for bad in [Double.nan, .infinity, -.infinity] {
            for row in 0..<25 {
                var x = [Double](repeating: 1, count: 25)
                x[row] = bad
                lu.ftran(&x)
                #expect(x.count == 25 && x.contains { !$0.isFinite }, "\(bad) in row \(row)")
            }
        }
    }
}
