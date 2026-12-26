// Review of group LU-06 (singular bases of the sparse LU factorization), rows LU-06.1 to
// LU-06.5. `ReviewLU06FindingTests`: one bare failing test per finding of the review.
// `ReviewLU06ConfirmationTests`: what the review checked and found sound and no test of the
// group pins, and the tests that kill the mutants the group's suite lets pass. The families
// and the copies of the engine's repair here are the reviewer's own.

import Foundation
import Testing
import ZTronLPCore
import ZTronLPTestSupport
@testable import ZTronLPNumerics

private typealias Report = (positions: [Int32], rows: [Int32])

/// A basis: the columns of A by their entries, and the column each position holds (n + i is
/// the logical of row i).
private struct Drawn {
    var m: Int
    var columns: [[(row: Int, value: Double)]]
    var basic: [Int32]
    var n: Int { columns.count }

    /// The problem. `order` permutes the stored entries of each column (`nil`: ascending rows).
    func lp(shuffledBy seed: UInt64? = nil) -> CompiledLP {
        var start = [0]
        var index: [Int32] = []
        var values: [Double] = []
        var rng = SeededGenerator(seed: seed ?? 0)
        for column in columns {
            var entries = column.sorted { $0.row < $1.row }
            if seed != nil { entries.shuffle(using: &rng) }
            for entry in entries {
                index.append(Int32(entry.row))
                values.append(entry.value)
            }
            start.append(index.count)
        }
        return CompiledLP(
            a: SparseCSC(rows: Int32(m), cols: Int32(n), colStart: start, rowIndex: index, values: values),
            c: [Double](repeating: 0, count: n), xl: [Double](repeating: 0, count: n), xu: [Double](repeating: inf, count: n),
            rl: [Double](repeating: 0, count: m), ru: [Double](repeating: 1, count: m))
    }

    /// The positions that hold a structural column.
    var structural: [Int] { basic.indices.filter { Int(basic[$0]) < n } }
}

/// The 1-norm condition number of the basis matrix, from an inverse made column by column with
/// `dgesv`; infinity when `dgesv` finds an exact zero pivot.
private func condition(_ basic: [Int32], _ lp: CompiledLP) -> Double {
    let b = basisMatrix(basic, lp)
    let m = lp.m
    var norm = 0.0
    var inverse = 0.0
    for p in 0..<m {
        var unit = [Double](repeating: 0, count: m)
        unit[p] = 1
        guard let x = denseSolve(b, unit) else { return .infinity }
        inverse = max(inverse, x.reduce(0) { $0 + $1.magnitude })
        norm = max(norm, (0..<m).reduce(0) { $0 + b[$1, p].magnitude })
    }
    let product = norm * inverse
    return product.isNaN ? .infinity : product
}

/// An LP-like basis of order m: a hidden order of the rows; position p is the logical of its
/// home row with probability `logicals`, otherwise a structural column with an entry in its
/// home row and up to four more, in rows earlier in the hidden order (a triangle) or, for a
/// column of the nucleus (the last third), anywhere in the nucleus. The values by `kind`: 0,
/// ±1 and small integers; 1, magnitudes 0.01 to 100, uniform in the exponent; 2, multiples of
/// a quarter. `spread`: rows and columns times 10^±spread. Three nonbasic columns follow.
/// Redrawn until the condition number is below `limit`.
private func draw(m: Int, kind: Int, logicals: Double, spread: Int = 0, limit: Double = 1e6, seed: UInt64) -> Drawn {
    var attempt: UInt64 = 0
    while true {
        var rng = SeededGenerator(seed: seed &* 1_000_003 &+ attempt)
        attempt += 1
        func value() -> Double {
            let sign = rng.chance(0.5) ? 1.0 : -1.0
            switch kind {
            case 0: return sign * Double([1, 1, 1, 2, 3, 5][rng.integer(in: 0...5)])
            case 1:
                var v = 0.01
                let exponent = rng.uniform(in: 0...4)
                for _ in 0..<Int(exponent) { v *= 10 }
                return sign * v * (1 + 9 * (exponent - exponent.rounded(.down)))
            default: return sign * Double(rng.integer(in: 1...40)) / 4
            }
        }
        var home = Array(0..<m)
        home.shuffle(using: &rng)
        let nucleus = m - m / 3
        var columns: [[(row: Int, value: Double)]] = []
        var places: [Int?] = []
        for k in 0..<m {
            if rng.chance(logicals) {
                places.append(nil)
                continue
            }
            var held: [Int: Double] = [home[k]: value()]
            for _ in 0..<rng.integer(in: 0...4) {
                let other = k >= nucleus ? rng.integer(in: 0...(m - 1)) : rng.integer(in: 0...k)
                if held[home[other]] == nil { held[home[other]] = value() }
            }
            places.append(columns.count)
            columns.append(held.map { (row: $0.key, value: $0.value) }.sorted { $0.row < $1.row })
        }
        for _ in 0..<3 { columns.append([(row: rng.integer(in: 0...(m - 1)), value: value())]) }
        if spread > 0 {
            func ten() -> Double {
                var v = 1.0
                let e = rng.integer(in: -spread...spread)
                for _ in 0..<abs(e) { v = e > 0 ? v * 10 : v / 10 }
                return v
            }
            let rows = (0..<m).map { _ in ten() }
            for j in columns.indices {
                let scale = ten()
                for k in columns[j].indices { columns[j][k].value *= scale * rows[columns[j][k].row] }
            }
        }
        var slots = Array(0..<m)
        slots.shuffle(using: &rng)
        var basic = [Int32](repeating: 0, count: m)
        for k in 0..<m { basic[slots[k]] = places[k].map { Int32($0) } ?? Int32(columns.count + home[k]) }
        let drawn = Drawn(m: m, columns: columns, basic: basic)
        if !drawn.structural.isEmpty, condition(basic, drawn.lp()) < limit { return drawn }
    }
}

/// The ways a basis of `draw` is made singular. The rank is m − k by construction: k columns
/// become equal to a kept one (or a power of two times it), or a combination of two kept ones,
/// or zero, or one of the three each; or k rows are emptied of their structural entries.
private enum Way: CaseIterable { case repeated, dependent, zeroColumn, zeroRow, mixed }

/// `drawn` with its rank lowered by k, or `nil` when it has too few columns or rows for that.
private func lowered(_ drawn: Drawn, by k: Int, _ way: Way, seed: UInt64) -> Drawn? {
    var rng = SeededGenerator(seed: seed)
    var made = drawn
    if way == .zeroRow {
        let basicLogicals = Set(drawn.basic.filter { Int($0) >= drawn.n }.map { Int($0) - drawn.n })
        var rows = (0..<drawn.m).filter { !basicLogicals.contains($0) }
        guard rows.count >= k else { return nil }
        rows.shuffle(using: &rng)
        let emptied = Set(rows.prefix(k))
        for j in made.columns.indices { made.columns[j].removeAll { emptied.contains($0.row) } }
        return made
    }
    var structural = drawn.structural
    structural.shuffle(using: &rng)
    guard structural.count >= k else { return nil }
    let changed = structural.prefix(k)
    let kept = (0..<drawn.m).filter { !changed.contains($0) }
    guard kept.count >= 2 else { return nil }
    func entries(_ position: Int) -> [(row: Int, value: Double)] {
        let j = Int(drawn.basic[position])
        return j < drawn.n ? drawn.columns[j] : [(row: j - drawn.n, value: -1)]
    }
    for (c, position) in changed.enumerated() {
        let j = Int(drawn.basic[position])
        let what = way == .mixed ? [Way.repeated, .dependent, .zeroColumn][c % 3] : way
        let first = kept[rng.integer(in: 0...(kept.count - 1))]
        switch what {
        case .repeated:
            let factor = [1.0, 1.0, 2.0, -0.5][rng.integer(in: 0...3)]
            made.columns[j] = entries(first).map { ($0.row, factor * $0.value) }
        case .dependent:
            var second = first
            while second == first { second = kept[rng.integer(in: 0...(kept.count - 1))] }
            var sum: [Int: Double] = [:]
            for (source, factor) in [(first, 1.0), (second, [1.0, -1.0, 2.0][rng.integer(in: 0...2)])] {
                for entry in entries(source) { sum[entry.row, default: 0] += factor * entry.value }
            }
            made.columns[j] = sum.filter { $0.value != 0 }.map { (row: $0.key, value: $0.value) }.sorted { $0.row < $1.row }
        default: made.columns[j] = []
        }
    }
    return made
}

/// The report of the sparse initializer: `nil` when the basis factors.
private func sparseReport(_ basic: [Int32], _ lp: CompiledLP) -> Report? {
    do {
        _ = try SparseLU(basic: basic, lp: lp)
        return nil
    } catch {
        guard case .singular(let positions, let rows) = error else {
            Issue.record("unexpected error \(error)")
            return ([], [])
        }
        return (positions, rows)
    }
}

/// The report of the dense factorization the simplex uses today.
private func denseLUReport(_ basic: [Int32], _ lp: CompiledLP) -> Report? {
    var dense = DenseLUBasis()
    do {
        try dense.refactor(basic: basic, lp: lp)
        return nil
    } catch {
        guard case .singular(let positions, let rows) = error else {
            Issue.record("unexpected error \(error)")
            return ([], [])
        }
        return (positions, rows)
    }
}

/// Each reported position given the logical of its paired row.
private func replaced(_ basic: [Int32], n: Int, _ positions: [Int32], _ rows: [Int32]) -> [Int32] {
    var next = basic
    for k in positions.indices { next[Int(positions[k])] = Int32(n) + rows[k] }
    return next
}

/// `SimplexEngine.refactorize` and `repairBasis` on `head` and `pos`, written from the engine a
/// second time (not from the copy in `SparseLUTests`): up to four repairs, then the
/// all-logical basis. `anyLogical` counts the pairs whose logical was basic already.
private func engineLoop(
    _ basic: [Int32], _ lp: CompiledLP, _ report: ([Int32]) -> Report?
) -> (head: [Int32], repairs: Int, slack: Bool, anyLogical: Int) {
    let n = lp.n
    let m = lp.m
    var head = basic
    var pos = [Int32](repeating: -1, count: n + m)
    for p in 0..<m { pos[Int(head[p])] = Int32(p) }
    var attempts = 0
    var repairs = 0
    var anyLogical = 0
    while let found = report(head) {
        attempts += 1
        guard attempts <= 4, !found.positions.isEmpty else {
            return ((0..<m).map { Int32(n + $0) }, repairs, true, anyLogical)
        }
        repairs += 1
        for (k, position) in found.positions.enumerated() {
            var logical = n + Int(found.rows[k])
            if pos[logical] >= 0 {
                anyLogical += 1
                guard let other = (0..<m).first(where: { pos[n + $0] < 0 }) else { continue }
                logical = n + other
            }
            let evicted = Int(head[Int(position)])
            head[Int(position)] = Int32(logical)
            pos[logical] = position
            pos[evicted] = -1
        }
    }
    return (head, repairs, false, anyLogical)
}

/// What is wrong with a report on this basis by point 1 (a): lists of one length, not empty,
/// ascending, in range, none named by a pivot of a run of the same factorization.
private func wrongIn(_ report: Report, _ basic: [Int32], _ lp: CompiledLP) -> [String] {
    var wrong: [String] = []
    var workspace = SparseLU.Workspace(basic: basic, lp: lp)
    _ = workspace.factorize(pivotThreshold: 0.1, dropTolerance: 1e-14, singularityTolerance: 1e-11)
    let pivotedPositions = Set(workspace.pivots.map(\.position))
    let pivotedRows = Set(workspace.pivots.map(\.row))
    if report.positions.isEmpty || report.positions.count != report.rows.count { wrong.append("lengths") }
    if report.positions.count != lp.m - workspace.pivots.count { wrong.append("not m − pivots") }
    for (list, pivoted, name) in [(report.positions, pivotedPositions, "position"), (report.rows, pivotedRows, "row")] {
        if zip(list, list.dropFirst()).contains(where: { $0 >= $1 }) { wrong.append("\(name)s not ascending") }
        if list.contains(where: { $0 < 0 || $0 >= Int32(lp.m) }) { wrong.append("\(name) out of range") }
        if list.contains(where: { pivoted.contains($0) }) { wrong.append("a pivoted \(name)") }
    }
    return wrong
}

/// The singular cases of the review: orders 6 to 40, the three kinds of values, a tenth to six
/// tenths of logicals, each way with k = 1 to 5.
private func singularFamily(_ count: Int, from seed: UInt64, spread: Int = 0) -> [(label: String, k: Int, whole: Drawn, drawn: Drawn)] {
    var cases: [(label: String, k: Int, whole: Drawn, drawn: Drawn)] = []
    var next = seed
    while cases.count < count {
        let index = cases.count
        let m = [6, 9, 14, 20, 28, 40][index % 6]
        let way = Way.allCases[(index / 6) % 5]
        let k = 1 + (index / 30) % 5
        let whole = draw(m: m, kind: index % 3, logicals: [0.1, 0.3, 0.6][(index / 3) % 3], spread: spread, limit: spread > 0 ? 1e14 : 1e6, seed: next)
        next += 1
        guard let made = lowered(whole, by: min(k, m / 3), way, seed: next) else { continue }
        cases.append(("seed \(next - 1) m=\(m) \(way) k=\(min(k, m / 3))", min(k, m / 3), whole, made))
    }
    return cases
}

/// The largest error of `ftran` and `btran` on one right-hand side, relative to
/// 1 + (largest entry of B) · (largest entry of the solution).
private func solveResidual(_ lu: SparseLU, _ basic: [Int32], _ lp: CompiledLP, seed: UInt64) -> Double {
    let b = basisMatrix(basic, lp)
    var rng = SeededGenerator(seed: seed)
    let rhs = randomVector(lp.m, &rng)
    var x = rhs
    lu.ftran(&x)
    var y = rhs
    lu.btran(&y)
    let largest = b.storage.map(\.magnitude).max() ?? 0
    return max(
        residual(b, x, rhs) / (1 + largest * Vec.maxAbs(x)), residual(b.transposed(), y, rhs) / (1 + largest * Vec.maxAbs(y)))
}

/// An 8 × 8 basis one short of full rank: position 1 holds column 3, which is −1/2 times
/// column 1 in position 2; positions 3, 5 and 7 hold the logicals of rows 0, 4 and 3.
private let oneShortOfEight = Drawn(
    m: 8,
    columns: [
        [(0, 3), (1, 2), (4, -1)], [(0, 3), (4, -1), (5, -2)], [(0, 1), (6, 1)], [(0, -1.5), (4, 0.5), (5, 1)],
        [(7, 5)], [(2, 1)], [(6, -1)], [(0, 3)],
    ],
    basic: [4, 3, 1, 8, 0, 12, 2, 11])

@Suite struct ReviewLU06FindingTests {
    /// Today's default path (existing code): the dense report and `SimplexEngine.repairBasis`
    /// together. An 8 × 8 basis with small whole entries, one short of full rank: position 1
    /// holds −1/2 times the column of position 2 (`oneShortOfEight`). Putting out ONE column for one
    /// logical is enough, and the sparse report does it (the first
    /// confirmation test).
    /// `DenseLUBasis` names healthy positions beside it (H1); the logical of a row it names is
    /// basic already, `repairBasis` then takes "any nonbasic logical", which leaves the basis
    /// singular again, and after four repairs the engine falls back to the all-logical basis:
    /// 5 structural columns are lost where 1 had to go. Seen in the engine itself
    /// (`refactorize` on this basis), pinned here on a copy of its loop.
    @Test func theRepairWithTheDenseReportPutsOutOneColumnOfABasisOneShort() {
        let drawn = oneShortOfEight
        let lp = drawn.lp()
        let end = engineLoop(drawn.basic, lp) { denseLUReport($0, lp) }
        let left = end.head.count { Int($0) < lp.n }
        #expect(left == drawn.structural.count - 1, "\(left) of \(drawn.structural.count) structural columns are left after \(end.repairs) repairs, all-logical: \(end.slack)")
    }

    /// The doc of `init(basic:lp:…)` says that `DenseLUBasis` "reports the same basis in its own
    /// order". It is not a matter of order: on 1,004 of 1,500 singular bases of the review
    /// the dense report names MORE positions than the rank is short (H1), so another repaired
    /// basis comes out. Red while the sentence stands.
    @Test func theDocOfTheThrowDoesNotCallTheDenseReportTheSameInAnotherOrder() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let source = try String(contentsOf: root.appendingPathComponent("Sources/ZTronLPNumerics/SparseLU.swift"), encoding: .utf8)
        let words = source.split(whereSeparator: { $0 == " " || $0 == "\n" || $0 == "/" }).joined(separator: " ")
        let stands = words.contains("reports the same basis in its own order")
        #expect(!stands, "the sentence is still there")
    }
}

@Suite struct ReviewLU06ConfirmationTests {
    /// The engine's loop with the sparse report puts out exactly as many columns as the rank is
    /// short, in one repair, and never needs "any nonbasic logical": on the basis of the finding
    /// above and on 60 singular bases of the reviewer's own.
    @Test func theEnginesRepairWithTheSparseReportPutsOutOnlyWhatIsShort() {
        let cases = [("one short of eight", 1, oneShortOfEight)] + singularFamily(60, from: 12_000).map { ($0.label, $0.k, $0.drawn) }
        for (label, k, drawn) in cases {
            let lp = drawn.lp()
            let end = engineLoop(drawn.basic, lp) { sparseReport($0, lp) }
            #expect(end.repairs == 1 && !end.slack && end.anyLogical == 0, "\(label): \(end)")
            #expect(Set(drawn.basic).subtracting(end.head).count == k, "\(label): \(end.head)")
        }
    }

    /// Point 1 (a) and (b), and point 2, on 150 singular bases of the reviewer's own (every way
    /// of `Way` with k = 1 to 5, logicals already basic, condition number below 1e6 before
    /// the rank was lowered): exactly k positions and k active rows, ascending; no reported row
    /// has its logical in the basis; the logicals of the reported rows give a basis that
    /// factors at once and solves; and so does every other pairing tried: another pairing is
    /// the same set of columns in other positions, so the two matrices differ by a
    /// permutation of columns.
    @Test func theReportOfASingularBasisIsRepairedInOneRoundByAnyPairing() {
        for (index, c) in singularFamily(150, from: 5000).enumerated() {
            let (basic, lp) = (c.drawn.basic, c.drawn.lp())
            guard let report = sparseReport(basic, lp) else {
                Issue.record("\(c.label): factored")
                continue
            }
            #expect(wrongIn(report, basic, lp) == [], "\(c.label)")
            #expect(report.positions.count == c.k, "\(c.label): \(report)")
            #expect(!report.rows.contains { basic.contains(Int32(lp.n) + $0) }, "\(c.label): a logical that is basic already")
            var rng = SeededGenerator(seed: UInt64(index))
            for turn in 0..<4 {
                var rows = report.rows
                if turn == 1 { rows.reverse() }
                if turn > 1 { rows.shuffle(using: &rng) }
                let repaired = replaced(basic, n: lp.n, report.positions, rows)
                guard let lu = try? SparseLU(basic: repaired, lp: lp) else {
                    Issue.record("\(c.label): rows \(rows) for \(report.positions) do not repair at once")
                    continue
                }
                let error = solveResidual(lu, repaired, lp, seed: UInt64(index))
                #expect(error <= 1e-13, "\(c.label): \(error)")
            }
        }
    }

    /// The lists in full where they can be read off the matrix: a 6 × 6 with four zero columns
    /// (0, 2, 4, 5) and one entry each in positions 1 and 3 (rows 4 and 0).
    @Test func fourPositionsAndFourRowsAreNamedInOrder() {
        let drawn = Drawn(m: 6, columns: [[], [(4, 3)], [], [(0, 2)], [], []], basic: [0, 1, 2, 3, 4, 5])
        #expect(throws: NumericalError.singular(positions: [0, 2, 4, 5], rows: [1, 2, 3, 5])) {
            _ = try SparseLU(basic: drawn.basic, lp: drawn.lp())
        }
    }

    /// What is reported is what is left at the END: here the last singleton phase, after the
    /// last elimination step, still takes a pivot. [[2, 1, 0], [1, 2, 0], [0, 0, 0]]: the step
    /// on (0, 0) leaves 1.5 in (1, 1), a singleton; position 2 and row 2 are left.
    @Test func theReportIsTakenAfterTheLastSingletonPhase() {
        let drawn = Drawn(m: 3, columns: [[(0, 2), (1, 1)], [(0, 1), (1, 2)], []], basic: [0, 1, 2])
        #expect(throws: NumericalError.singular(positions: [2], rows: [2])) {
            _ = try SparseLU(basic: drawn.basic, lp: drawn.lp())
        }
    }

    /// The basis of the LU-05.1 test that names column 3 in positions 3 and 7: that test now
    /// asks for one position and one row; here the row is asked to be one that repairs.
    @Test func theRowReportedForAColumnNamedTwiceRepairs() {
        let lp = matrixLP(rows: 12, density: 0.5, seed: 5)
        var twice = (0..<12).map { Int32($0) }
        twice[7] = 3
        guard let report = sparseReport(twice, lp) else {
            Issue.record("a column named twice factored")
            return
        }
        #expect(wrongIn(report, twice, lp) == [])
        #expect(sparseReport(replaced(twice, n: lp.n, report.positions, report.rows), lp) == nil)
    }

    /// A second round. The −1 of the logical that repairs a basis of small entries is its new
    /// largest entry, and the floor rises to 1e-11: 1e-12 · [[2, 1], [1, 2]] beside a copy of its
    /// first column is one short; repaired, its two healthy columns are below the floor, and
    /// the second round puts them out too. Every round takes columns out for good, so it ends.
    @Test func aRepairThatRaisesTheFloorNeedsASecondRound() {
        let small: [[(row: Int, value: Double)]] = [[(0, 2e-12), (1, 1e-12)], [(0, 1e-12), (1, 2e-12)], [(0, 2e-12), (1, 1e-12)]]
        let drawn = Drawn(m: 3, columns: small, basic: [0, 1, 2])
        let lp = drawn.lp()
        let first = sparseReport(drawn.basic, lp)
        #expect(first?.positions == [2] && first?.rows == [2], "\(String(describing: first))")
        let once = replaced(drawn.basic, n: 3, first?.positions ?? [], first?.rows ?? [])
        let second = sparseReport(once, lp)
        #expect(second?.positions == [0, 1] && second?.rows == [0, 1], "\(String(describing: second))")
        #expect(sparseReport(replaced(once, n: 3, second?.positions ?? [], second?.rows ?? []), lp) == nil)
    }

    /// Point 1 (c). If row r is still active and its logical is basic in position q, the −1 is
    /// the one entry of q and no step can have changed it (no pivot row holds an entry in q),
    /// so q is a singleton that the seeded queue has offered: it was refused, and only the floor
    /// refuses a −1. On 60 bases with one column times 1e13: such rows are reported, each with
    /// the position of its logical; with a floor below 1 the same bases report none.
    @Test func aReportedRowsLogicalIsBasicOnlyWhereTheFloorIsAboveOne() {
        var met = 0
        for i in 0..<60 {
            var drawn = draw(m: [6, 10, 16, 25][i % 4], kind: i % 3, logicals: 0.4, seed: 900_000 + UInt64(i))
            let j = Int(drawn.basic[drawn.structural[i % drawn.structural.count]])
            for k in drawn.columns[j].indices { drawn.columns[j][k].value *= 1e13 }
            let (basic, lp) = (drawn.basic, drawn.lp())
            let report = sparseReport(basic, lp) ?? ([], [])
            for row in report.rows {
                guard let q = basic.firstIndex(of: Int32(lp.n) + row) else { continue }
                met += 1
                #expect(report.positions.contains(Int32(q)), "case \(i): row \(row), its logical in position \(q)")
            }
            let largest = basisMatrix(basic, lp).storage.map(\.magnitude).max() ?? 0
            #expect(largest > 1e11, "case \(i)")
            var workspace = SparseLU.Workspace(basic: basic, lp: lp)
            _ = workspace.factorize(pivotThreshold: 0.1, dropTolerance: 1e-14, singularityTolerance: 0.5 / largest)
            let left = workspace.unpivoted().rows
            #expect(!left.contains { basic.contains(Int32(lp.n) + $0) }, "case \(i): \(left) with a floor of 0.5")
        }
        #expect(met > 60, "\(met) reported rows whose logical is basic")
    }

    /// A reported POSITION can hold a logical, at ordinary magnitudes: a structural column
    /// (2, 0) beside the logical of row 0. The lower position is pivoted, the logical is what is
    /// left, and the logical of row 1 takes its place. So a repair can put a logical out, and
    /// the number of structural columns need not fall in a round.
    @Test func theLogicalOfTwoParallelColumnsCanBeTheOnePutOut() {
        let drawn = Drawn(m: 2, columns: [[(0, 2)]], basic: [0, 1])
        let report = sparseReport(drawn.basic, drawn.lp())
        #expect(report?.positions == [1] && report?.rows == [1], "\(String(describing: report))")
        #expect(sparseReport([0, 2], drawn.lp()) == nil)
    }

    /// Point 2, determinism: the same basis twice gives the same report, and with the entries of
    /// every column stored in another order the same positions (which rows are left can then
    /// change: F3 of LU-04) and a report that repairs.
    @Test func thePositionsDoNotDependOnTheOrderOfTheStoredEntries() {
        for (index, c) in singularFamily(60, from: 9000).enumerated() {
            let basic = c.drawn.basic
            let report = sparseReport(basic, c.drawn.lp())
            let again = sparseReport(basic, c.drawn.lp())
            #expect(report?.positions == again?.positions && report?.rows == again?.rows, "\(c.label)")
            let lp = c.drawn.lp(shuffledBy: UInt64(index))
            guard let other = sparseReport(basic, lp) else {
                Issue.record("\(c.label): factored with its entries shuffled")
                continue
            }
            #expect(other.positions == report?.positions, "\(c.label)")
            #expect(sparseReport(replaced(basic, n: lp.n, other.positions, other.rows), lp) == nil, "\(c.label)")
        }
    }

    /// Point 6: 200 LP-like bases of order 10 to 50 with logicals, magnitudes 0.01 to 100 and a
    /// condition number below 1e6 (`condition`): none is thrown, and each solves.
    @Test func aHealthyBasisWithLogicalsIsNeverThrown() {
        for i in 0..<200 {
            let drawn = draw(m: [10, 16, 25, 36, 50][i % 5], kind: 1, logicals: [0.1, 0.3, 0.6][i % 3], seed: 700_000 + UInt64(i))
            let lp = drawn.lp()
            guard let lu = try? SparseLU(basic: drawn.basic, lp: lp) else {
                Issue.record("case \(i): a healthy basis was thrown")
                continue
            }
            let error = solveResidual(lu, drawn.basic, lp, seed: UInt64(i))
            #expect(error <= 1e-13, "case \(i): \(error)")
        }
    }
}
