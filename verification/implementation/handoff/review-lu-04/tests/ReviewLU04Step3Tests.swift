// Review of step LU-04.3 (the second half of `eliminate`: the update through the scatter, and
// fill), this step alone.
// `ReviewLU04Step3FindingTests`: one test per finding, red while the finding stands.
// `ReviewLU04Step3ConfirmationTests`: what the review checked and found sound that the group's
// tests do not pin.

import Foundation
import Testing
import ZTronLPCore
@testable import ZTronLPNumerics
import ZTronLPTestSupport

private typealias S3Workspace = SparseLU.Workspace

// MARK: - Helpers of this file

/// The active matrix a second time: a value and "is stored" for every place. The review's own
/// elimination step runs on it.
private struct S3Shadow {
    var value: [[Double]]
    var stored: [[Bool]]

    /// Removes the pivot row's multiple from every row that stores an entry in position j.
    /// The product is formed first, then subtracted from what is there; a place with nothing
    /// stored starts from nothing. What comes out as 0 or smaller than `tolerance` is not
    /// stored. Returns the multiplier of each row that has one.
    mutating func step(_ i: Int, _ j: Int, tolerance: Double) -> [Int: Double] {
        var multipliers: [Int: Double] = [:]
        let pivotValues = value[i]
        let pivotStored = stored[i]
        for p in value.indices {
            stored[i][p] = false
            value[i][p] = 0
        }
        for k in value.indices where stored[k][j] {
            let ratio = value[k][j] / pivotValues[j]
            multipliers[k] = ratio
            stored[k][j] = false
            value[k][j] = 0
            for p in value.indices where p != j && pivotStored[p] {
                let product = ratio * pivotValues[p]
                let result = stored[k][p] ? value[k][p] - product : -product
                let keep = result != 0 && !(abs(result) < tolerance)
                stored[k][p] = keep
                value[k][p] = keep ? result : 0
            }
        }
        return multipliers
    }
}

/// A workspace from stored places, each row's entries and each list in a shuffled order, and
/// in the lists `stale` extra namings per position: of rows with no entry there (a row that
/// lost it) and of rows that hold one (named twice, or more often).
private func s3Built(_ shadow: S3Shadow, stale: Int, _ rng: inout SeededGenerator) -> S3Workspace {
    let m = shadow.value.count
    var w = S3Workspace(m: m)
    for i in 0..<m {
        for p in (0..<m).filter({ shadow.stored[i][$0] }).shuffled(using: &rng) {
            w.rows[i].append(S3Workspace.Entry(position: Int32(p), value: shadow.value[i][p]))
            w.positionRows[p].append(Int32(i))
            w.rowCount[i] += 1
            w.colCount[p] += 1
            w.largest = max(w.largest, abs(shadow.value[i][p]))
        }
    }
    for p in 0..<m {
        for _ in 0..<stale { w.positionRows[p].append(Int32(rng.integer(in: 0...(m - 1)))) }
        w.positionRows[p].shuffle(using: &rng)
    }
    return w
}

/// What differs between the workspace and the shadow: equal values, one entry per
/// place, both counts, every entry's row named by the list, the scatter cleared.
private func s3Differences(_ w: S3Workspace, _ shadow: S3Shadow) -> [String] {
    let m = shadow.value.count
    var wrong: [String] = []
    for i in 0..<m {
        var seen = [Bool](repeating: false, count: m)
        for entry in w.rows[i] {
            let p = Int(entry.position)
            if seen[p] { wrong.append("row \(i) holds position \(p) twice") }
            seen[p] = true
            if entry.value != shadow.value[i][p] {
                wrong.append("(\(i), \(p)) is \(entry.value), not \(shadow.value[i][p])")
            }
            if !w.positionRows[p].contains(Int32(i)) { wrong.append("list \(p) does not name row \(i)") }
        }
        if seen != shadow.stored[i] { wrong.append("the pattern of row \(i)") }
        if w.rowCount[i] != shadow.stored[i].count(where: { $0 }) { wrong.append("rowCount \(i)") }
    }
    for p in 0..<m where w.colCount[p] != (0..<m).count(where: { shadow.stored[$0][p] }) { wrong.append("colCount \(p)") }
    if w.scatter.contains(where: { $0 != 0 }) || w.scatterMark.contains(true) || !w.scatterLoaded.isEmpty {
        wrong.append("the scatter is not cleared")
    }
    return wrong
}

/// How the values of a random matrix are drawn.
private enum S3Values: String, CaseIterable {
    case uniform, signs, mixedSize, storedZeros, twinPositions
}

private func s3Random(_ m: Int, density: Double, _ kind: S3Values, _ rng: inout SeededGenerator) -> S3Shadow {
    var shadow = S3Shadow(
        value: [[Double]](repeating: [Double](repeating: 0, count: m), count: m),
        stored: [[Bool]](repeating: [Bool](repeating: false, count: m), count: m))
    let diagonal = (0..<m).shuffled(using: &rng)
    for i in 0..<m {
        for p in 0..<m where p == diagonal[i] || rng.chance(density) {
            let sign = rng.chance(0.5) ? 1.0 : -1.0
            let value: Double
            switch kind {
            case .uniform, .twinPositions: value = rng.uniform(in: -1...1)
            case .signs: value = sign
            case .mixedSize: value = sign * pow(10, rng.uniform(in: -6...6))
            case .storedZeros: value = p != diagonal[i] && rng.chance(0.25) ? 0 : sign * Double(rng.integer(in: 1...4))
            }
            shadow.value[i][p] = value
            shadow.stored[i][p] = true
        }
    }
    if kind == .twinPositions && m > 1 {
        for i in 0..<m {
            shadow.value[i][m - 1] = shadow.value[i][0]
            shadow.stored[i][m - 1] = shadow.stored[i][0]
        }
    }
    return shadow
}

/// The matrix of the finding: `n` pivot rows (one ±1 in a position of their own, ±1 in
/// position 0, the signs alternating down the rows), and `r` rows with a 1 in each of those n
/// positions, held together by a block of r − 1 further positions with a diagonal. Every step
/// on a pivot row puts an entry of the r rows into position 0, and the next one cancels it.
private func s3Alternating(pivots n: Int, rows r: Int) -> S3Workspace {
    let m = n + r + 2
    var w = S3Workspace(m: m)
    func put(_ i: Int, _ p: Int, _ v: Double) {
        w.rows[i].append(S3Workspace.Entry(position: Int32(p), value: v))
        w.positionRows[p].append(Int32(i))
        w.rowCount[i] += 1
        w.colCount[p] += 1
        w.largest = max(w.largest, abs(v))
    }
    for t in 0..<n {
        put(t, 0, t % 2 == 0 ? 1 : -1)
        put(t, 1 + t, 1)
    }
    for k in 0..<(r + 2) {
        if k < r { for t in 0..<n { put(n + k, 1 + t, 1) } }
        for q in 0..<(r + 1) { put(n + k, 1 + n + q, q == k ? 4 : 1 / Double(2 + q + k)) }
    }
    return w
}

@Suite struct ReviewLU04Step3FindingTests {
    /// A position's list grows without bound: a fill appends the row without a search, a drop
    /// leaves the naming, so a row that loses and regains its entry is named once more each
    /// time, not "twice" as the invariant on `Workspace` says. On this nonsingular matrix of
    /// order 153 the list of position 0 ends at more than eight times the order; without
    /// repeated namings a list names each row once, at most 153. Every `columnMax` and
    /// every search over the position walks all of it, each repeated naming at the cost of
    /// the row's length. The bound leaves room for a repair that compacts a list only when
    /// it has doubled.
    @Test func aPositionsListStaysWithinTwiceTheOrder() {
        var w = s3Alternating(pivots: 101, rows: 50)
        let count = w.factorize(pivotThreshold: 0.1, dropTolerance: 1e-14, singularityTolerance: 1e-11)
        #expect(count == w.m, "the matrix is factored completely")
        let longest = w.positionRows.map(\.count).max() ?? 0
        #expect(longest <= 2 * w.m, "a list of \(longest) namings at order \(w.m)")
    }
}

@Suite struct ReviewLU04Step3ConfirmationTests {
    /// The step written a second time (`S3Shadow.step`), compared after every step of a full
    /// elimination, value for value. The matrices: five kinds of values, order 2 to 18, rows and
    /// lists shuffled, up to four stale or repeated namings in every list. The pivots: the
    /// search's, or any entry that can be a pivot. The multipliers are one per row, whatever
    /// the list repeats; a row that is not in the eta keeps its entries, order and all; with
    /// the search's pivots at the threshold 0.1 no multiplier is above 10, not even by a
    /// rounding.
    @Test func everyStepIsTheStepWrittenASecondTime() {
        var steps = 0, filled = 0, dropped = 0, repeated = 0
        var largestMultiplier = 0.0
        for kind in S3Values.allCases {
            for trial in 0..<60 {
                var rng = SeededGenerator(seed: UInt64(trial) &* 7919 &+ UInt64(kind.rawValue.count) &* 104_729)
                let m = rng.integer(in: 2...18)
                var shadow = s3Random(m, density: rng.uniform(in: 0.08...0.6), kind, &rng)
                var w = s3Built(shadow, stale: trial % 5, &rng)
                let tolerance = [0, 1e-14, 1e-3][trial % 3]
                let bySearch = trial % 2 == 0
                let label = "\(kind) \(trial)"
                #expect(s3Differences(w, shadow) == [], "\(label): the start")
                var wrong: [String] = []
                while wrong.isEmpty {
                    var next: (row: Int32, position: Int32)?
                    if bySearch {
                        next = w.choosePivot(singularityTolerance: 1e-11)
                    } else {
                        var places: [(row: Int32, position: Int32)] = []
                        for i in 0..<m {
                            for p in 0..<m where shadow.stored[i][p] && shadow.value[i][p] != 0 { places.append((Int32(i), Int32(p))) }
                        }
                        if !places.isEmpty { next = places[rng.integer(in: 0...(places.count - 1))] }
                    }
                    guard let (i, j) = next else { break }
                    let before = w
                    let list = w.positionRows[Int(j)].filter { shadow.stored[Int($0)][Int(j)] }
                    if list.count > Set(list).count { repeated += 1 }
                    let expected = shadow.step(Int(i), Int(j), tolerance: tolerance)
                    guard w.eliminate(row: i, position: j, dropTolerance: tolerance) else {
                        wrong.append("refused")
                        break
                    }
                    steps += 1
                    wrong += s3Differences(w, shadow)
                    let eta = w.lEtas[w.lEtas.count - 1]
                    if eta.rows.count != expected.count || Set(eta.rows).count != eta.rows.count { wrong.append("the rows of the eta: \(eta.rows)") }
                    for (k, multiplier) in zip(eta.rows, eta.multipliers) {
                        if expected[Int(k)] != multiplier { wrong.append("the multiplier of row \(k)") }
                        if bySearch { largestMultiplier = max(largestMultiplier, multiplier.magnitude) }
                        let gained = w.rowCount[Int(k)] - (before.rowCount[Int(k)] - 1)
                        if gained > 0 { filled += gained }
                        if gained < 0 { dropped -= gained }
                    }
                    for k in 0..<m where k != Int(i) && expected[k] == nil {
                        let same = w.rows[k].map(\.position) == before.rows[k].map(\.position)
                            && w.rows[k].map(\.value) == before.rows[k].map(\.value)
                        if !same { wrong.append("row \(k) is not in the eta and changed") }
                    }
                    for p in 0..<m where !before.rows[Int(i)].contains(where: { Int($0.position) == p }) {
                        if w.positionRows[p] != before.positionRows[p] || w.colCount[p] != before.colCount[p] {
                            wrong.append("position \(p) is not in the pivot row and changed")
                        }
                    }
                }
                #expect(wrong == [], "\(label), step \(w.pivots.count)")
            }
        }
        print("REVIEW LU-04.3: \(steps) steps, \(filled) filled, \(dropped) dropped, \(repeated) with a repeated naming, largest multiplier \(largestMultiplier)")
        #expect(steps > 1000 && filled > 500 && dropped > 100 && repeated > 100)
        #expect(largestMultiplier > 5 && largestMultiplier <= 10, "E6")
    }
    /// Whatever the lists repeat, the factors are the same: `factorize` on a workspace whose
    /// lists name rows up to eight times too often, or name rows with no entry, against the
    /// same workspace with clean lists. The number of pivots is equal on every matrix; when
    /// it is m, so are the pivot, the multipliers and the U row of every pivoted row.
    @Test func repeatedAndStaleNamingsDoNotChangeTheFactors() {
        /// Per pivot row: the position, the value, the multipliers by row, the U entries.
        func factors(_ w: S3Workspace) -> [String] {
            var lines = [String](repeating: "", count: w.m)
            for (t, pivot) in w.pivots.enumerated() {
                let eta = zip(w.lEtas[t].rows, w.lEtas[t].multipliers).sorted { $0.0 < $1.0 }.map { "\($0.0):\($0.1)" }
                let u = w.uRows[t].sorted { $0.position < $1.position }.map { "\($0.position):\($0.value)" }
                lines[Int(pivot.row)] = "\(pivot.position) \(pivot.value) \(eta) \(u)"
            }
            return lines
        }
        var complete = 0
        for kind in S3Values.allCases {
            for trial in 0..<20 {
                var rng = SeededGenerator(seed: UInt64(trial) &* 31 &+ UInt64(kind.rawValue.count) &* 1009)
                let m = rng.integer(in: 3...20)
                var clean = s3Built(s3Random(m, density: rng.uniform(in: 0.08...0.4), kind, &rng), stale: 0, &rng)
                var noisy = clean
                for p in 0..<m {
                    for _ in 0..<(8 * m) { noisy.positionRows[p].append(Int32(rng.integer(in: 0...(m - 1)))) }
                    noisy.positionRows[p].shuffle(using: &rng)
                }
                let count = clean.factorize(pivotThreshold: 0.1, dropTolerance: 1e-14, singularityTolerance: 1e-11)
                let again = noisy.factorize(pivotThreshold: 0.1, dropTolerance: 1e-14, singularityTolerance: 1e-11)
                #expect(count == again, "\(kind) \(trial)")
                if count == m {
                    complete += 1
                    #expect(factors(clean) == factors(noisy), "\(kind) \(trial)")
                }
            }
        }
        #expect(complete > 40, "\(complete) matrices factored completely")
    }

    /// E1 in doubles, with nothing dropped but exact zeros: after every step each row of B is
    /// its reduced row plus its multipliers times the U rows, within the rounding of the
    /// updates made (two roundings a step, against the sum of the magnitudes), on entries
    /// from 1e-6 to 1e6 too.
    @Test func everyRowComesBackWithinTheRoundingOfTheUpdates() {
        for kind in S3Values.allCases {
            for trial in 0..<12 {
                var rng = SeededGenerator(seed: UInt64(trial) &* 977 &+ UInt64(kind.rawValue.count))
                let m = rng.integer(in: 3...16)
                let shadow = s3Random(m, density: rng.uniform(in: 0.1...0.6), kind, &rng)
                var w = s3Built(shadow, stale: 2, &rng)
                var wrong = 0
                while let (i, j) = w.choosePivot(singularityTolerance: 1e-11), w.eliminate(row: i, position: j, dropTolerance: 0) {
                    var sum = w.denseMatrix()
                    var size = sum.map { $0.map(abs) }
                    for (t, eta) in w.lEtas.enumerated() {
                        for (k, multiplier) in zip(eta.rows + [eta.pivotRow], eta.multipliers + [1]) {
                            for entry in w.uRows[t] {
                                sum[Int(k)][Int(entry.position)] += multiplier * entry.value
                                size[Int(k)][Int(entry.position)] += abs(multiplier * entry.value)
                            }
                        }
                    }
                    for k in 0..<m {
                        for p in 0..<m {
                            let bound = 4 * Double(w.pivots.count + 1) * Double.ulpOfOne * size[k][p]
                            if abs(sum[k][p] - shadow.value[k][p]) > bound { wrong += 1 }
                        }
                    }
                }
                #expect(wrong == 0, "\(kind) \(trial): places of B that do not come back")
            }
        }
    }
}
