// Review of step LU-05.4 (`SparseLU.solveUTranspose`, the Uᵀ part of `btran`), this step
// alone. The step has no finding that asks for a red test, so there is one suite: what was
// checked and found sound and the tests of the group do not pin, and the tests that kill the
// mutants the group's suite lets pass.
//
// Nothing is shared with `SparseLUTests`: the factors are written here, by step, with rows and
// positions in two unrelated orders, or taken from bases whose rows were shuffled; and Uᵀ is
// expanded by this file's own code.

import Testing
import ZTronLPCore
@testable import ZTronLPNumerics
import ZTronLPTestSupport

private typealias R4Workspace = SparseLU.Workspace

/// A shuffled 0..<m.
private func order(_ m: Int, _ rng: inout SeededGenerator) -> [Int] {
    var result = Array(0..<m)
    for k in stride(from: m - 1, to: 0, by: -1) { result.swapAt(k, rng.integer(in: 0...k)) }
    return result
}

/// Factors with empty etas: step t pivots on (`steps[t].row`, `steps[t].position`) with the
/// value `steps[t].pivot`, and its U row is that entry and `steps[t].others`.
private func factors(
    m: Int, _ steps: [(row: Int, position: Int, pivot: Double, others: [(position: Int, value: Double)])]
) -> SparseLU {
    var workspace = R4Workspace(m: m)
    for step in steps {
        workspace.pivots.append(.init(row: Int32(step.row), position: Int32(step.position), value: step.pivot))
        workspace.lEtas.append(.init(pivotRow: Int32(step.row), rows: [], multipliers: []))
        var entries = step.others.map { R4Workspace.Entry(position: Int32($0.position), value: $0.value) }
        // The pivot's own entry stands anywhere in the row.
        entries.insert(.init(position: Int32(step.position), value: step.pivot), at: entries.count / 2)
        workspace.uRows.append(entries)
    }
    return SparseLU(factors: workspace)
}

/// Uᵀ as dense equations: `result[p][i]` is the coefficient, in the equation of basis position
/// p, of the unknown of row i: the entry in p of the U row whose pivot row is i. The pivot's
/// own coefficient is `pivots[t].value`.
private func denseUTranspose(_ lu: SparseLU) -> [[Double]] {
    var equations = [[Double]](repeating: [Double](repeating: 0, count: lu.m), count: lu.m)
    for (pivot, row) in zip(lu.pivots, lu.uRows) {
        for entry in row where entry.position != pivot.position {
            equations[Int(entry.position)][Int(pivot.row)] += entry.value
        }
        equations[Int(pivot.position)][Int(pivot.row)] += pivot.value
    }
    return equations
}

@Suite struct ReviewLU05Step4ConfirmationTests {
    /// The index spaces, exactly. The 4 × 4 example of the group pairs rows and positions by a
    /// map that is its own inverse (0 ↔ 3, 1 ↔ 2), and the bases of LU-04 have their large
    /// entries on the diagonal. Here 100 upper triangular U of order 3 to 40 have a row order
    /// and a position order drawn apart, whole entries and pivots ±1/2, ±1, ±2, ±4; c = Uᵀ·v is
    /// formed from a whole v, so every step of the solve is exact and v must come back equal,
    /// entry for entry, by row.
    @Test func aKnownSolutionComesBackExactlyWhenRowsAndPositionsAreUnrelated() {
        var rng = SeededGenerator(seed: 5_404_001)
        var notItsOwnInverse = 0
        for trial in 0..<100 {
            let m = rng.integer(in: 3...40)
            let rowOf = order(m, &rng)
            let positionOf = order(m, &rng)
            var positionOfRow = [Int](repeating: 0, count: m)
            for t in 0..<m { positionOfRow[rowOf[t]] = positionOf[t] }
            if (0..<m).contains(where: { positionOfRow[positionOfRow[$0]] != $0 }) { notItsOwnInverse += 1 }
            let pivotValues: [Double] = [0.5, -0.5, 1, -1, 2, -2, 4, -4]
            let lu = factors(
                m: m,
                (0..<m).map { t in
                    var others: [(position: Int, value: Double)] = []
                    for s in (t + 1)..<max(m, t + 1) where rng.chance(0.3) {
                        others.append((positionOf[s], Double(rng.integer(in: -6...6))))
                    }
                    return (rowOf[t], positionOf[t], pivotValues[rng.integer(in: 0...7)], others)
                })
            let expected = (0..<m).map { _ in Double(rng.integer(in: -9...9)) }
            var c = denseUTranspose(lu).map { equation in zip(equation, expected).reduce(0.0) { $0 + $1.0 * $1.1 } }
            let v = lu.solveUTranspose(&c)
            #expect(v == expected, "trial \(trial), m = \(m)")
            for pivot in lu.pivots {
                #expect(c[Int(pivot.position)] == pivot.value * expected[Int(pivot.row)], "trial \(trial): what c keeps")
            }
        }
        #expect(notItsOwnInverse >= 90, "\(notItsOwnInverse) of 100 pairings are not their own inverse")
    }

    /// The same through `init(basic:lp:)`, on 100 bases whose rows were shuffled, so that the
    /// dominant entries are off the diagonal: Uᵀ·v against c, each equation relative to the sum
    /// of the magnitudes of its terms.
    @Test func theEquationsHoldOnBasesWithShuffledRows() {
        var rng = SeededGenerator(seed: 5_404_002)
        var worst = 0.0
        var steps = 0
        var apart = 0
        var withEntries = 0
        for trial in 0..<100 {
            let m = rng.integer(in: 4...60)
            let rowTo = order(m, &rng)
            var entries: [(row: Int, col: Int, value: Double)] = []
            for j in 0..<m {
                for i in 0..<m where i != j && rng.chance(4.0 / Double(m)) {
                    entries.append((rowTo[i], j, rng.uniform(in: -3...3)))
                }
                entries.append((rowTo[j], j, rng.uniform(in: 4...9)))
            }
            let lp = CompiledLP(
                a: SparseCSC.fromTriplets(rows: m, cols: m, entries), c: [Double](repeating: 0, count: m),
                xl: [Double](repeating: 0, count: m), xu: [Double](repeating: inf, count: m),
                rl: [Double](repeating: 0, count: m), ru: [Double](repeating: 1, count: m))
            guard let lu = try? SparseLU(basic: (0..<m).map { Int32($0) }, lp: lp) else {
                Issue.record("trial \(trial): the initializer threw")
                continue
            }
            steps += m
            apart += lu.pivots.filter { $0.row != $0.position }.count
            if lu.uRows.contains(where: { $0.count > 1 }) { withEntries += 1 }
            let c = randomVector(m, &rng, in: -5...5)
            var reduced = c
            let v = lu.solveUTranspose(&reduced)
            #expect(v.count == m && v.allSatisfy(\.isFinite), "trial \(trial)")
            for (p, equation) in denseUTranspose(lu).enumerated() {
                var sum = -c[p]
                var size = abs(c[p])
                for i in 0..<m where equation[i] != 0 {
                    sum += equation[i] * v[i]
                    size += abs(equation[i] * v[i])
                }
                worst = max(worst, abs(sum) / size)
            }
        }
        print("LU-05.4 review: largest relative miss of an equation \(worst); \(apart) of \(steps) pivots have row ≠ position; \(withEntries) of 100 U with entries off the pivot")
        #expect(worst <= 1e-14, "an equation of Uᵀ·v = c is missed by \(worst) of the sum of its terms")
        #expect(apart * 10 >= steps * 9 && withEntries >= 90)
    }

    /// Only a pivot of exactly zero is skipped. A small one is divided by, whatever its size: a
    /// basis whose entries are all small is as good as any other. (Kills: a skip below a
    /// tolerance.)
    @Test func aSmallPivotIsNotTakenForAZeroOne() {
        for scale in [0x1p-30, 0x1p-60, 0x1p-500, -0x1p-500] {
            let lu = factors(m: 2, [(1, 0, scale, [(1, 3 * scale)]), (0, 1, 2 * scale, [])])
            // v = (5, 7) by row: position 0 holds 7·scale, position 1 holds 3·7·scale + 2·5·scale.
            var c = [7 * scale, 31 * scale]
            #expect(lu.solveUTranspose(&c) == [5, 7], "pivots of size \(scale)")
        }
        for zero in [0.0, -0.0] {
            let lu = factors(m: 2, [(1, 0, zero, [(1, 3)]), (0, 1, 2, [])])
            var c: [Double] = [7, 10]
            #expect(lu.solveUTranspose(&c) == [5, 0], "a pivot of \(zero)")
            #expect(c == [7, 10], "a pivot of \(zero): its row takes nothing from c")
        }
    }

    /// v_t is one division, rounded once: 49 · (1/49) is not 1 in doubles, and 1/u overflows for
    /// a subnormal u whose quotient does not. (Kills: a product with the reciprocal.)
    @Test func aPivotIsDividedByNotMultipliedByItsReciprocal() {
        let lu = factors(m: 2, [(1, 0, 49, []), (0, 1, 0x1p-1060, [])])
        var c: [Double] = [49, 0x1.8p-1059]
        #expect(lu.solveUTranspose(&c) == [3, 1])
    }

    /// A U row is applied also when its v_t is zero, as `solveL` applies an eta: an infinity or
    /// a NaN stored in U (LU-04 can leave one beside a finite pivot when an update overflows)
    /// is not hidden, and the sign of a zero is that of the subtraction. (Kills: passing
    /// over v_t = 0.)
    @Test func aURowIsAppliedAlsoForAZeroResult() {
        for bad in [Double.infinity, -.infinity, .nan] {
            let lu = factors(m: 3, [(2, 0, 2, [(1, bad)]), (0, 1, 4, []), (1, 2, 1, [])])
            var c: [Double] = [0, 8, 3]
            let v = lu.solveUTranspose(&c)
            #expect(v[0].isNaN && v[1] == 3 && v[2] == 0, "an entry of \(bad) times 0")
        }
        let lu = factors(m: 2, [(1, 0, 1, [(1, -1)]), (0, 1, 1, [])])
        var c: [Double] = [0, -0.0]
        let v = lu.solveUTranspose(&c)
        #expect(v[0] == 0 && v[0].sign == .plus, "−0 − (−1 · 0) is +0")
    }

    /// Factors short of m pivots: a row without a pivot keeps 0, and c keeps, in a position
    /// without a pivot, what the U rows left there. No pivot at all: zeros, and c as it was.
    @Test func factorsShortOfMLeaveZerosInTheRowsWithoutAPivot() {
        let lu = factors(m: 3, [(2, 0, 2, [(1, 5), (2, 1)]), (0, 2, 4, [(1, 1)])])
        var c: [Double] = [6, 1, 11]
        #expect(lu.solveUTranspose(&c) == [2, 0, 3])
        #expect(c == [6, -16, 8])
        var untouched: [Double] = [1, 2, 3]
        #expect(SparseLU(m: 3).solveUTranspose(&untouched) == [0, 0, 0])
        #expect(untouched == [1, 2, 3])
        var empty: [Double] = []
        #expect(SparseLU(m: 0).solveUTranspose(&empty) == [])
    }
}
