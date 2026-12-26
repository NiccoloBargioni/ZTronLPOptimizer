// Review of step LU-05.5 (`SparseLU.btran`), this step alone: confirmations of what the
// group's tests do not pin. The review has no finding with a test, so there is no suite
// `ReviewLU05Step5FindingTests`. The bases, the reference solve and the products are this
// file's own: nothing of `SparseLUTests.swift` or of `denseSolve` is used.

import Testing
import ZTronLPCore
import ZTronLPTestSupport
@testable import ZTronLPNumerics

#if canImport(Darwin)
import Darwin
#endif

private struct ReviewBasis {
    var label: String
    var lp: CompiledLP
    var basic: [Int32]
    /// B by columns, one column per basis position: (row, value), written here from the
    /// same numbers as the problem and never read back from it.
    var columns: [[(row: Int, value: Double)]]
    var m: Int { columns.count }
}

/// An LP-like basis: logicals (−1), a triangular part of structurals (singleton pivots) and
/// a square nucleus, with the rows and the basis positions permuted independently, so that a
/// logical or a pivot stands in the position of its own row only by chance.
private func reviewBasis(seed: UInt64) -> ReviewBasis {
    var rng = SeededGenerator(seed: seed)
    let m = rng.integer(in: 8...60)
    let nucleus = min(m, rng.integer(in: 3...12))
    let logicalShare = [0.1, 0.35, 0.6][Int(seed % 3)]
    let wide = seed % 4 == 3
    func value(_ rng: inout SeededGenerator) -> Double {
        let magnitude = wide ? [0.01, 0.5, 1, 3, 40, 700][rng.integer(in: 0...5)] : [0.5, 1, 1, 1, 2, 3][rng.integer(in: 0...5)]
        return (rng.chance(0.5) ? magnitude : -magnitude) * (rng.chance(0.5) ? 1 : rng.uniform(in: 0.8...1.2))
    }
    // In the unpermuted order: the first k columns are triangular (entries on and below the
    // diagonal), the last `nucleus` ones are a block with a full cycle and random entries.
    let k = m - nucleus
    var plain: [(logical: Bool, entries: [(row: Int, value: Double)])] = []
    for j in 0..<m {
        if j < k, rng.chance(logicalShare) {
            plain.append((true, [(j, -1)]))
            continue
        }
        var entries: [(row: Int, value: Double)] = [(j, value(&rng))]
        if j < k {
            for _ in 0..<rng.integer(in: 0...4) where j + 1 < m {
                let i = rng.integer(in: (j + 1)...(m - 1))
                if !entries.contains(where: { $0.row == i }) { entries.append((i, value(&rng))) }
            }
        } else {
            for i in k..<m where i != j && rng.chance(0.45) { entries.append((i, value(&rng))) }
        }
        plain.append((false, entries))
    }
    let rowOf = (0..<m).shuffled(using: &rng)
    let order = (0..<m).shuffled(using: &rng)
    // The structurals take shuffled column indices among 2m, so `basic` is in no order.
    let n = 2 * m
    var names = (0..<n).shuffled(using: &rng)
    var triplets: [(row: Int, col: Int, value: Double)] = []
    var basic: [Int32] = []
    var columns: [[(row: Int, value: Double)]] = []
    for p in 0..<m {
        let column = plain[order[p]]
        let entries = column.entries.map { (row: rowOf[$0.row], value: $0.value) }
        columns.append(entries)
        if column.logical {
            basic.append(Int32(n + entries[0].row))
        } else {
            let name = names.removeLast()
            basic.append(Int32(name))
            for entry in entries { triplets.append((entry.row, name, entry.value)) }
        }
    }
    // What is not basic holds entries too, so that a wrong column would show.
    for name in names { triplets.append((rng.integer(in: 0...(m - 1)), name, 11)) }
    let lp = CompiledLP(
        a: SparseCSC.fromTriplets(rows: m, cols: n, triplets), c: [Double](repeating: 0, count: n),
        xl: [Double](repeating: 0, count: n), xu: [Double](repeating: .infinity, count: n),
        rl: [Double](repeating: 0, count: m), ru: [Double](repeating: 1, count: m))
    return ReviewBasis(label: "seed \(seed) m=\(m) nucleus=\(nucleus)", lp: lp, basic: basic, columns: columns)
}

/// Bᵀ·y: by basis position, from y by row.
private func transposedProduct(_ basis: ReviewBasis, _ y: [Double]) -> [Double] {
    basis.columns.map { column in column.reduce(0.0) { $0 + $1.value * y[$1.row] } }
}

/// B·x: by row, from x by basis position.
private func product(_ basis: ReviewBasis, _ x: [Double]) -> [Double] {
    var result = [Double](repeating: 0, count: basis.m)
    for (p, column) in basis.columns.enumerated() {
        for entry in column { result[entry.row] += entry.value * x[p] }
    }
    return result
}

/// Bᵀ·y = c by Gaussian elimination with partial pivoting, written here; one refinement
/// step. `nil` when a pivot is below 1e-9: such a basis is passed over by the tests.
private func ownTransposedSolve(_ basis: ReviewBasis, _ c: [Double]) -> [Double]? {
    let m = basis.m
    func solve(_ rhs: [Double]) -> [Double]? {
        var a = [[Double]](repeating: [Double](repeating: 0, count: m + 1), count: m)
        for p in 0..<m {
            for entry in basis.columns[p] { a[p][entry.row] = entry.value }
            a[p][m] = rhs[p]
        }
        for s in 0..<m {
            var best = s
            for i in s..<m where abs(a[i][s]) > abs(a[best][s]) { best = i }
            if abs(a[best][s]) < 1e-9 { return nil }
            a.swapAt(s, best)
            let pivotRow = a[s]
            for i in (s + 1)..<max(m, s + 1) where a[i][s] != 0 {
                let factor = a[i][s] / pivotRow[s]
                for q in s...m where pivotRow[q] != 0 { a[i][q] -= factor * pivotRow[q] }
            }
        }
        var y = [Double](repeating: 0, count: m)
        for s in (0..<m).reversed() {
            var rest = a[s][m]
            for q in (s + 1)..<max(m, s + 1) { rest -= a[s][q] * y[q] }
            y[s] = rest / a[s][s]
        }
        return y
    }
    guard let first = solve(c) else { return nil }
    let left = zip(c, transposedProduct(basis, first)).map { $0 - $1 }
    guard let correction = solve(left) else { return nil }
    return zip(first, correction).map { $0 + $1 }
}

private func largest(_ v: [Double]) -> Double { v.reduce(0) { max($0, abs($1)) } }

private func apart(_ a: [Double], _ b: [Double]) -> Double {
    guard a.count == b.count, a.allSatisfy(\.isFinite), b.allSatisfy(\.isFinite) else { return .infinity }
    return zip(a, b).reduce(0) { max($0, abs($1.0 - $1.1)) }
}

private func vector(_ m: Int, _ rng: inout SeededGenerator) -> [Double] {
    (0..<m).map { _ in rng.uniform(in: -5...5) }
}

@Suite struct ReviewLU05Step5ConfirmationTests {
    /// 200 LP-like bases with rows and positions permuted independently: `btran` of c by
    /// basis position is y by row, against this file's own elimination on Bᵀ, a dense and a
    /// unit c each; and most pivots stand off the diagonal, which is what makes a mistake of
    /// position against row visible.
    @Test func btranSolvesTheTransposeOnPermutedLPLikeBases() {
        var worst = 0.0
        var worstLabel = ""
        var solved = 0
        var pivots = 0
        var offDiagonal = 0
        var withEtas = 0
        var emptyEtas = 0
        for seed in 1...200 as ClosedRange<UInt64> {
            let basis = reviewBasis(seed: seed)
            var rng = SeededGenerator(seed: seed &+ 9000)
            var unit = [Double](repeating: 0, count: basis.m)
            unit[rng.integer(in: 0...(basis.m - 1))] = 1
            for c in [vector(basis.m, &rng), unit] {
                guard let reference = ownTransposedSolve(basis, c) else { continue }
                guard let lu = try? SparseLU(basic: basis.basic, lp: basis.lp) else {
                    Issue.record("\(basis.label): the initializer threw")
                    continue
                }
                var y = c
                lu.btran(&y)
                let miss = apart(y, reference) / largest(reference)
                #expect(miss <= 1e-8, "\(basis.label): off by \(miss)")
                if miss > worst { (worst, worstLabel) = (miss, basis.label) }
                solved += 1
                pivots += lu.pivots.count
                offDiagonal += lu.pivots.filter { $0.row != $0.position }.count
                withEtas += lu.etas.filter { !$0.rows.isEmpty }.count
                emptyEtas += lu.etas.filter { $0.rows.isEmpty }.count
            }
        }
        #expect(solved >= 380, "\(solved) solves")
        #expect(offDiagonal * 10 > pivots * 9, "\(offDiagonal) of \(pivots) pivots off the diagonal")
        #expect(withEtas > 1000 && emptyEtas > 1000)
        print("REVIEW permuted: solved \(solved) worst \(worst) \(worstLabel) off \(offDiagonal)/\(pivots) etas \(withEtas) empty \(emptyEtas)")
    }

    /// The simplex's pivot row and pivot column: `btran(Bᵀ·e_r)` is e_r at row r and
    /// `ftran(B·e_p)` is e_p at position p, for every r and p of 40 of the bases; and
    /// cᵀ·ftran(b) = btran(c)ᵀ·b on all 200.
    @Test func unitVectorsComeBackAtTheirIndexAndTheSolvesAreAdjoint() {
        var worstUnit = 0.0
        var worstPair = 0.0
        for seed in 1...200 as ClosedRange<UInt64> {
            let basis = reviewBasis(seed: seed)
            guard ownTransposedSolve(basis, [Double](repeating: 1, count: basis.m)) != nil,
                let lu = try? SparseLU(basic: basis.basic, lp: basis.lp)
            else { continue }
            var rng = SeededGenerator(seed: seed &+ 17_000)
            let b = vector(basis.m, &rng)
            let c = vector(basis.m, &rng)
            var x = b
            lu.ftran(&x)
            var y = c
            lu.btran(&y)
            let left = zip(c, x).reduce(0.0) { $0 + $1.0 * $1.1 }
            let right = zip(y, b).reduce(0.0) { $0 + $1.0 * $1.1 }
            let scale = zip(c, x).reduce(0.0) { $0 + abs($1.0 * $1.1) } + zip(y, b).reduce(0.0) { $0 + abs($1.0 * $1.1) }
            let pair = abs(left - right) / scale
            #expect(pair <= 1e-10, "\(basis.label): the pair is \(pair) apart")
            worstPair = max(worstPair, pair)
            if seed > 40 { continue }
            for index in 0..<basis.m {
                var unit = [Double](repeating: 0, count: basis.m)
                unit[index] = 1
                var row = transposedProduct(basis, unit)
                lu.btran(&row)
                var column = product(basis, unit)
                lu.ftran(&column)
                let miss = max(apart(row, unit), apart(column, unit))
                #expect(miss <= 1e-8, "\(basis.label): e_\(index) comes back off by \(miss)")
                worstUnit = max(worstUnit, miss)
            }
        }
        print("REVIEW pair \(worstPair) unit \(worstUnit)")
    }

    /// Two basis positions exchanged in `basic`, and the same two entries of c: y, by row, is
    /// the same to rounding. Not bit for bit in general: a tie of the pivot search goes to
    /// the lower position, so the pivots can come in another order.
    @Test func exchangingTwoPositionsLeavesTheResultByRow() {
        var worst = 0.0
        var sameBits = 0
        var compared = 0
        for seed in 1...200 as ClosedRange<UInt64> {
            let basis = reviewBasis(seed: seed)
            var rng = SeededGenerator(seed: seed &+ 23_000)
            let c = vector(basis.m, &rng)
            guard ownTransposedSolve(basis, c) != nil else { continue }
            let p = rng.integer(in: 0...(basis.m - 2))
            let q = rng.integer(in: (p + 1)...(basis.m - 1))
            var basic = basis.basic
            basic.swapAt(p, q)
            var y = c
            var exchanged = c
            exchanged.swapAt(p, q)
            (try? SparseLU(basic: basis.basic, lp: basis.lp))?.btran(&y)
            (try? SparseLU(basic: basic, lp: basis.lp))?.btran(&exchanged)
            let miss = apart(y, exchanged) / largest(y)
            #expect(miss <= 1e-8, "\(basis.label): positions \(p) and \(q) exchanged move y by \(miss)")
            worst = max(worst, miss)
            compared += 1
            if y.map(\.bitPattern) == exchanged.map(\.bitPattern) { sameBits += 1 }
        }
        #expect(compared >= 190)
        print("REVIEW exchange: worst \(worst), same bits \(sameBits) of \(compared)")
    }

    /// What LU-08 assumes: `SparseLU.btran` and `DenseLUBasis.btran` take the same c by
    /// position and give the same y by row, on 50 of the bases, and both leave a residual
    /// of Bᵀ·y = c of the size of rounding, relative to the sum of the magnitudes.
    @Test func btranAgreesWithTheDenseBasisFactorization() {
        var worst = 0.0
        var sparseError = 0.0
        var denseError = 0.0
        var compared = 0
        for seed in 151...200 as ClosedRange<UInt64> {
            let basis = reviewBasis(seed: seed)
            var dense = DenseLUBasis()
            guard (try? dense.refactor(basic: basis.basic, lp: basis.lp)) != nil else { continue }
            guard let lu = try? SparseLU(basic: basis.basic, lp: basis.lp) else {
                Issue.record("\(basis.label): dense LU factors the basis and sparse LU throws")
                continue
            }
            var rng = SeededGenerator(seed: seed &+ 31_000)
            let c = vector(basis.m, &rng)
            var y = c
            lu.btran(&y)
            var reference = c
            dense.btran(&reference)
            let miss = apart(y, reference) / largest(reference)
            // Largest seen 1.5e-9, on an ill-conditioned basis: the backward errors below are
            // what holds both to rounding.
            #expect(miss <= 1e-7, "\(basis.label): \(miss) from dense LU")
            worst = max(worst, miss)
            let size = basis.columns.map { $0.reduce(0.0) { $0 + abs($1.value) } }.max() ?? 0
            let one = apart(transposedProduct(basis, y), c) / (size * largest(y) + largest(c))
            let two = apart(transposedProduct(basis, reference), c) / (size * largest(reference) + largest(c))
            #expect(one <= 1e-13, "\(basis.label): backward error \(one), dense LU's \(two)")
            sparseError = max(sparseError, one)
            denseError = max(denseError, two)
            compared += 1
        }
        #expect(compared >= 45)
        print("REVIEW dense: compared \(compared) worst \(worst) backward \(sparseError) dense \(denseError)")
    }

    /// Where the two differ, for LU-08: a NaN in c reaches only the rows its position is tied
    /// to by a stored entry, where dense LU multiplies it by the zeros it stores too. So a
    /// check for a value that is not finite has to look at every entry of the result.
    @Test func aNotANumberStaysInItsBlock() {
        let lp = CompiledLP(
            a: SparseCSC.fromTriplets(rows: 3, cols: 1, [(row: 0, col: 0, value: 1.0)]), c: [0], xl: [0], xu: [.infinity],
            rl: [0, 0, 0], ru: [1, 1, 1])
        // Position 0 is the logical of row 2, position 1 that of row 0, position 2 that of row 1.
        let basic: [Int32] = [3, 1, 2]
        var y: [Double] = [.nan, 1, 2]
        (try? SparseLU(basic: basic, lp: lp))?.btran(&y)
        #expect(y[0] == -1 && y[1] == -2 && y[2].isNaN, "\(y)")
        var dense = DenseLUBasis()
        try? dense.refactor(basic: basic, lp: lp)
        var reference: [Double] = [.nan, 1, 2]
        dense.btran(&reference)
        var zero: [Double] = [0, 0, 0]
        dense.btran(&zero)
        var sparseZero: [Double] = [0, 0, 0]
        (try? SparseLU(basic: basic, lp: lp))?.btran(&sparseZero)
        print("REVIEW nan: sparse \(y) dense \(reference); zeros sparse \(sparseZero) dense \(zero)")
    }

    /// The doc comment's "the sum runs in the order the eta is stored", bit for bit: the two
    /// loops of §5.3 written out here, one running subtraction per eta in storage order, give
    /// the bits of `btran`. A sum in another order, or one collected and subtracted once,
    /// passes every test of the group and fails here; LU-10.4 (flat arrays, "no behaviour
    /// change") is held to the same bits.
    @Test func theSumOverAnEtaRunsInStorageOrderBitForBit() {
        var reversedDiffers = 0
        for seed in 1...200 as ClosedRange<UInt64> {
            let basis = reviewBasis(seed: seed)
            guard let lu = try? SparseLU(basic: basis.basic, lp: basis.lp) else { continue }
            var rng = SeededGenerator(seed: seed &+ 41_000)
            let c = vector(basis.m, &rng)
            func expected(backward: Bool) -> [UInt64] {
                var byPosition = c
                var byRow = [Double](repeating: 0, count: basis.m)
                for t in 0..<basis.m {
                    let v = byPosition[Int(lu.pivots[t].position)] / lu.pivots[t].value
                    for entry in lu.uRows[t] { byPosition[Int(entry.position)] -= entry.value * v }
                    byRow[Int(lu.pivots[t].row)] = v
                }
                for t in (0..<basis.m).reversed() {
                    let eta = lu.etas[t]
                    let places = backward ? Array(eta.rows.indices.reversed()) : Array(eta.rows.indices)
                    for s in places { byRow[Int(lu.pivots[t].row)] -= eta.multipliers[s] * byRow[Int(eta.rows[s])] }
                }
                return byRow.map(\.bitPattern)
            }
            var y = c
            lu.btran(&y)
            #expect(y.map(\.bitPattern) == expected(backward: false), "\(basis.label): not the bits of the storage order")
            if y.map(\.bitPattern) != expected(backward: true) { reversedDiffers += 1 }
        }
        #expect(reversedDiffers > 0, "the bases do not tell the two orders apart")
        print("REVIEW order: reversed differs on \(reversedDiffers)")
    }

    /// No entry of the result is cut off for being small: c scaled by 2⁻⁸⁰ gives y scaled by
    /// 2⁻⁸⁰, bit for bit. The group's tests all measure against a largest entry near 1, so a
    /// loop that sets small results to zero passes them.
    @Test func aSmallRightHandSideGivesTheSameResultScaled() {
        let scale = 0x1p-80
        for seed in 1...50 as ClosedRange<UInt64> {
            let basis = reviewBasis(seed: seed)
            guard let lu = try? SparseLU(basic: basis.basic, lp: basis.lp) else { continue }
            var rng = SeededGenerator(seed: seed &+ 53_000)
            let c = vector(basis.m, &rng)
            var y = c
            lu.btran(&y)
            var small = c.map { $0 * scale }
            lu.btran(&small)
            #expect(small.map(\.bitPattern) == y.map { ($0 * scale).bitPattern }, "\(basis.label)")
        }
    }

    /// §5.7: a solve costs O(nonzeros of the factors + m). A bidiagonal basis of 16 times the
    /// order takes about 16 times the thread's CPU time (a cost of m² would take 256 times).
    @Test func theCostOfBtranGrowsWithTheFactorsAndNotWithTheSquareOfTheOrder() {
        #if canImport(Darwin)
        func seconds(_ m: Int, repeats: Int) -> Double {
            var workspace = SparseLU.Workspace(m: m)
            for t in 0..<m {
                let next = Int32(t + 1)
                let last = t + 1 == m
                workspace.pivots.append(.init(row: Int32(t), position: Int32(t), value: 2))
                workspace.lEtas.append(.init(pivotRow: Int32(t), rows: last ? [] : [next], multipliers: last ? [] : [0.5]))
                workspace.uRows.append([.init(position: Int32(t), value: 2)] + (last ? [] : [.init(position: next, value: 1)]))
            }
            let lu = SparseLU(factors: workspace)
            var best = Double.infinity
            for _ in 0..<5 {
                var y = [Double](repeating: 1, count: m)
                let start = clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID)
                for _ in 0..<repeats { lu.btran(&y) }
                best = min(best, Double(clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID) - start) / Double(repeats) * 1e-9)
            }
            return best
        }
        let small = seconds(1_000, repeats: 8)
        let large = seconds(16_000, repeats: 1)
        #expect(large / small < 80, "16 times the order takes \(large / small) times the CPU time")
        print("REVIEW cost: \(small) s, \(large) s, ratio \(large / small)")
        #endif
    }

    /// About the tests, not the code: the group's own matrices (`matrixLP` with
    /// `mixedBasis`) are pivoted almost wholly on the diagonal, row p with position p, which
    /// is why the permuted bases above are kept.
    @Test func theBasesOfTheGroupsTestsArePivotedMostlyOnTheDiagonal() {
        var off = 0
        var total = 0
        for (m, density) in [(12, 0.05), (40, 0.1), (90, 0.03), (160, 0.02)] as [(Int, Double)] {
            for (trial, share) in [1.0, 0.7, 0.4, 0.1].enumerated() {
                let seed = UInt64(m * 1000 + trial)
                let lp = matrixLP(rows: m, density: density, seed: seed)
                guard let lu = try? SparseLU(basic: mixedBasis(lp, structural: share, seed: seed &+ 7), lp: lp) else { continue }
                off += lu.pivots.filter { $0.row != $0.position }.count
                total += m
            }
        }
        print("REVIEW diagonal: \(off) of \(total) off")
        #expect(off * 2 < total)
    }
}
