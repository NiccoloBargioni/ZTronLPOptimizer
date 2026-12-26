// Review of group LU-04 (elimination and fill of the sparse LU factorization: the scatter,
// `eliminate`, fill, drops, `factorize`, `fillRatio`), the whole group.
// `ReviewLU04GroupFindingTests`: one bare test per finding, red while the finding stands.
// `ReviewLU04GroupConfirmationTests`: what the review checked across the steps and at the
// group's edge and found sound that neither `SparseLUTests` nor the five step reviews pin,
// and the tests that kill the mutants the whole suite lets pass.

import Foundation
import Testing
import ZTronLPCore
@testable import ZTronLPNumerics
import ZTronLPTestSupport

private typealias G4Workspace = SparseLU.Workspace

// MARK: - The reviewer's own bases

private struct G4Random {
    var state: UInt64
    init(_ seed: UInt64) { state = seed &+ 0x9E37_79B9_7F4A_7C15 }
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
    mutating func uniform() -> Double { Double(next() >> 11) * (1.0 / 9_007_199_254_740_992.0) }
    /// 0 ..< n, n > 0.
    mutating func below(_ n: Int) -> Int { Int(next() % UInt64(n)) }
    mutating func chance(_ p: Double) -> Bool { uniform() < p }
    mutating func between(_ low: Double, _ high: Double) -> Double { low + (high - low) * uniform() }
    mutating func sign() -> Double { next() & 1 == 0 ? 1 : -1 }
    mutating func shuffle<T>(_ a: inout [T]) {
        if a.count < 2 { return }
        for i in stride(from: a.count - 1, to: 0, by: -1) { a.swapAt(i, below(i + 1)) }
    }
}

private enum G4Values: String { case unit, coefficients, mixed }
private enum G4Long: String { case none, early, nucleus, late }

private struct G4Shape {
    var m: Int
    /// The order of the nucleus: what neither kind of singleton takes.
    var nucleus: Int
    /// Of the m − nucleus other pivots, the share that row singletons take.
    var rowShare = 0.4
    /// Of the positions that position singletons take, the share that are logical columns.
    var logicalShare = 0.5
    /// The entries of a nucleus position beside its two certain ones, on average.
    var nucleusExtra = 2.0
    /// The nucleus has a dominant diagonal (by column).
    var dominant = true
    var long = G4Long.none
    var longRows = 0
    /// The share of the positions it may stand in that a long row holds an entry in.
    var longShare = 0.5
    var values = G4Values.unit
    var seed: UInt64

    var label: String {
        "m=\(m) nucleus=\(nucleus) rows=\(rowShare) logical=\(logicalShare) extra=\(nucleusExtra) "
            + "\(dominant ? "dominant" : "free") long=\(long.rawValue)x\(longRows) \(values.rawValue) seed=\(seed)"
    }
}

private struct G4Matrix {
    var label: String
    var m: Int
    /// `columns[p]`: the entries of basis position p, rows ascending, no zero, no row twice.
    var columns: [[(row: Int, value: Double)]]

    var nonzeros: Int { columns.reduce(0) { $0 + $1.count } }
    var largest: Double { columns.reduce(0) { $1.reduce($0) { max($0, $1.value.magnitude) } } }

    /// Row-major, m · m.
    var dense: [Double] {
        var b = [Double](repeating: 0, count: m * m)
        for p in 0..<m { for entry in columns[p] { b[entry.row * m + p] = entry.value } }
        return b
    }
}

private let g4Coefficients: [Double] = [1, 1, 1, -1, -1, 2, -2, 3, 5, 10, 0.5, 0.25, 100, 0.01]

/// 10^x.
private func g4Pow10(_ x: Double) -> Double {
    var whole = Int(x.rounded(.down))
    let t = (x - Double(whole)) * 2.302585092994046
    var term = 1.0
    var sum = 1.0
    for k in 1...30 {
        term *= t / Double(k)
        sum += term
    }
    var result = sum
    while whole > 0 {
        result *= 10
        whole -= 1
    }
    while whole < 0 {
        result /= 10
        whole += 1
    }
    return result
}

/// An LP-like basis. In a hidden order of rows and positions the matrix is
///
///     P  x  x      P: upper triangular (a logical column, or a diagonal entry and up to two
///     0  N  0         entries in earlier rows of P): position singletons, one by one
///     0  y  R      N: the nucleus, at least two entries in every row and position
///                  R: lower triangular in its own positions: row singletons, one by one
///
/// with entries of the positions of N and R in the rows of P (x), and of the positions of R
/// in the rows of N (y). A long row is a row of P with entries in later positions (`early`:
/// it leaves with its position), a row of N with entries in the positions of R and N
/// (`nucleus`), or one of the last rows of R (`late`). Rows and positions are then permuted
/// at random. The review's cost harness builds its bases with the same text.
private func g4LPLike(_ s: G4Shape) -> G4Matrix {
    var rng = G4Random(s.seed)
    let m = s.m
    let n = min(s.nucleus, m)
    let n3 = Int((Double(m - n) * s.rowShare).rounded())
    let n1 = m - n - n3
    var columns = [[(row: Int, value: Double)]](repeating: [], count: m)
    var stamp = [Int](repeating: -1, count: m)

    var longRows: [Int] = []
    switch s.long {
    case .none: break
    case .early: for i in 0..<min(s.longRows, n1) { longRows.append(i * max(1, n1 / (4 * max(1, s.longRows)))) }
    case .nucleus: for i in 0..<min(s.longRows, n) { longRows.append(n1 + i) }
    case .late: for i in 0..<min(s.longRows, n3) { longRows.append(m - 1 - i) }
    }

    func off(_ rng: inout G4Random) -> Double {
        switch s.values {
        case .unit, .mixed: return rng.sign() * rng.between(0.1, 1)
        case .coefficients: return g4Coefficients[rng.below(g4Coefficients.count)]
        }
    }
    func diagonal(_ rng: inout G4Random) -> Double {
        switch s.values {
        case .unit, .mixed: return rng.sign() * rng.between(1, 4)
        case .coefficients: return g4Coefficients[rng.below(g4Coefficients.count)]
        }
    }

    for q in 0..<m {
        var entries: [(row: Int, value: Double)] = []
        func put(_ row: Int, _ value: Double) {
            if stamp[row] == q { return }
            stamp[row] = q
            entries.append((row, value))
        }
        if q < n1 {
            if rng.chance(s.logicalShare) {
                columns[q] = [(q, -1)]
                continue
            }
            put(q, diagonal(&rng))
            if q > 0 {
                for _ in 0..<rng.below(3) { put(q - 1 - rng.below(min(q, 20)), off(&rng)) }
            }
            if s.long == .early {
                for row in longRows where row < q && rng.chance(s.longShare) { put(row, off(&rng)) }
            }
        } else if q < n1 + n {
            // The nucleus: the diagonal, the place under it (cyclic), and others at random.
            var weight = 0.0
            var others: [(row: Int, value: Double)] = []
            if n > 1 {
                let under = n1 + (q - n1 + 1) % n
                others.append((under, off(&rng)))
                stamp[under] = q
                let chance = s.nucleusExtra / Double(max(1, n - 2))
                if chance >= 1 {
                    for row in n1..<(n1 + n) where row != q && stamp[row] != q {
                        stamp[row] = q
                        others.append((row, off(&rng)))
                    }
                } else if chance > 0 {
                    let count = Int(s.nucleusExtra) + (rng.chance(s.nucleusExtra - Double(Int(s.nucleusExtra))) ? 1 : 0)
                    for _ in 0..<count {
                        let row = n1 + rng.below(n)
                        if row != q && stamp[row] != q {
                            stamp[row] = q
                            others.append((row, off(&rng)))
                        }
                    }
                }
                if s.long == .nucleus {
                    for row in longRows where row != q && stamp[row] != q && rng.chance(s.longShare) {
                        stamp[row] = q
                        others.append((row, off(&rng)))
                    }
                }
            }
            for other in others { weight += other.value.magnitude }
            stamp[q] = q
            entries.append((q, s.dominant ? rng.sign() * (weight + rng.between(0.5, 2)) : diagonal(&rng)))
            entries.append(contentsOf: others)
            if n1 > 0 {
                for _ in 0..<rng.below(3) { put(rng.below(n1), off(&rng)) }
            }
            if s.long == .early {
                for row in longRows where rng.chance(s.longShare) { put(row, off(&rng)) }
            }
        } else {
            put(q, diagonal(&rng))
            if q < m - 1 {
                for _ in 0..<rng.below(3) { put(q + 1 + rng.below(min(m - 1 - q, 20)), off(&rng)) }
            }
            if n > 0 && rng.chance(0.3) { put(n1 + rng.below(n), off(&rng)) }
            if n1 > 0 {
                for _ in 0..<rng.below(3) { put(rng.below(n1), off(&rng)) }
            }
            switch s.long {
            case .early, .nucleus: for row in longRows where rng.chance(s.longShare) { put(row, off(&rng)) }
            case .late: for row in longRows where row > q && rng.chance(s.longShare) { put(row, off(&rng)) }
            case .none: break
            }
        }
        columns[q] = entries
    }

    // Mixed magnitudes: every row and every position has a scale from 1e-3 to 1e3, so the
    // entries go from about 1e-6 to 1e6.
    if s.values == .mixed {
        var rowScale = [Double](repeating: 1, count: m)
        for i in 0..<m { rowScale[i] = g4Pow10(rng.between(-3, 3)) }
        for q in 0..<m {
            if columns[q].count == 1 && columns[q][0].value == -1 { continue }
            let scale = g4Pow10(rng.between(-3, 3))
            for k in columns[q].indices { columns[q][k].value *= scale * rowScale[columns[q][k].row] }
        }
    }

    var rowOf = Array(0..<m)
    var positionOf = Array(0..<m)
    rng.shuffle(&rowOf)
    rng.shuffle(&positionOf)
    var permuted = [[(row: Int, value: Double)]](repeating: [], count: m)
    for q in 0..<m {
        permuted[positionOf[q]] = columns[q].map { (rowOf[$0.row], $0.value) }.sorted { $0.row < $1.row }
    }
    return G4Matrix(label: s.label, m: m, columns: permuted)
}

/// The positions that are structural columns, ascending, and for each other position the row
/// whose logical column it is: a position that holds −1 alone is the logical column of its row.
private func g4Columns(_ matrix: G4Matrix) -> (structural: [Int], logicalRow: [Int]) {
    var structural: [Int] = []
    var logicalRow = [Int](repeating: -1, count: matrix.m)
    for p in 0..<matrix.m {
        if matrix.columns[p].count == 1 && matrix.columns[p][0].value == -1 {
            logicalRow[p] = matrix.columns[p][0].row
        } else {
            structural.append(p)
        }
    }
    return (structural, logicalRow)
}

/// The matrix as a problem and a basis, for `Workspace.init(basic:lp:)`. The structural
/// columns stand in the problem in the order `order` gives (ascending position when `nil`),
/// and the basis names them so that the basis matrix is `matrix` whatever that order. With a
/// seed the entries of each column are stored in another order than ascending rows. With
/// `storedZeros` every structural column also stores one zero (0 or −0) in a row where the
/// matrix has none.
private func g4Problem(
    _ matrix: G4Matrix, order: [Int]? = nil, shuffleEntries seed: UInt64? = nil, storedZeros: Bool = false
) -> (lp: CompiledLP, basic: [Int32]) {
    let m = matrix.m
    let (structural, logicalRow) = g4Columns(matrix)
    let columnOrder = order ?? structural
    precondition(columnOrder.sorted() == structural)
    var colStart = [0]
    var rowIndex: [Int32] = []
    var values: [Double] = []
    var basic = [Int32](repeating: -1, count: m)
    var rng = G4Random(seed ?? 0)
    for (j, p) in columnOrder.enumerated() {
        var entries = matrix.columns[p]
        if storedZeros && entries.count < m {
            var row = (p * 7 + 3) % m
            while entries.contains(where: { $0.row == row }) { row = (row + 1) % m }
            entries.append((row, j % 2 == 0 ? 0.0 : -0.0))
            entries.sort { $0.row < $1.row }
        }
        if seed != nil { rng.shuffle(&entries) }
        for entry in entries {
            rowIndex.append(Int32(entry.row))
            values.append(entry.value)
        }
        colStart.append(values.count)
        basic[p] = Int32(j)
    }
    let n = columnOrder.count
    for p in 0..<m where logicalRow[p] >= 0 { basic[p] = Int32(n + logicalRow[p]) }
    let lp = CompiledLP(
        a: SparseCSC(rows: Int32(m), cols: Int32(n), colStart: colStart, rowIndex: rowIndex, values: values),
        c: [Double](repeating: 0, count: n), xl: [Double](repeating: 0, count: n),
        xu: [Double](repeating: .infinity, count: n), rl: [Double](repeating: 0, count: m),
        ru: [Double](repeating: 1, count: m))
    return (lp, basic)
}

private func g4Factorized(_ matrix: G4Matrix, storedZeros: Bool = false) -> G4Workspace {
    let (lp, basic) = g4Problem(matrix, storedZeros: storedZeros)
    var w = G4Workspace(basic: basic, lp: lp)
    _ = w.factorize(
        pivotThreshold: NumericsConstants.sparseLUPivotThreshold, dropTolerance: NumericsConstants.sparseLUDropTolerance,
        singularityTolerance: NumericsConstants.sparseLUSingularityTolerance)
    return w
}

// MARK: - What the factors must be

private struct G4Facts {
    var count = 0
    var problems: [String] = []
    /// The largest multiplier of a pivot whose row held more than one entry (a step that
    /// updates: the threshold bounds it), and of a pivot whose row held one (a row singleton:
    /// no threshold).
    var stepMultiplier = 0.0
    var singletonMultiplier = 0.0
    /// The largest |B − L·U − (what is left active)| over the places of the matrix.
    var miss = 0.0
    var largest = 0.0
    /// Entries left active at or above the floor: none when the count is short by the rule.
    var usableLeft = 0
    var activeLeft = 0
}

/// The records of a factorization against the matrix, read as group LU-05 will read them:
/// the pivots are a partial permutation with finite values at or above the floor; eta t
/// names rows pivoted later or never, each once, with finite multipliers; U row t holds its
/// pivot once and otherwise positions pivoted later or never, each once; the flags agree;
/// and row by row B is the sum of its multipliers times the U rows plus what the row still
/// holds. Sparse: it serves at any order.
private func g4Facts(_ w: G4Workspace, _ matrix: G4Matrix, tolerance: Double = 1e-11) -> G4Facts {
    var facts = G4Facts()
    let m = matrix.m
    let count = w.pivots.count
    facts.count = count
    facts.largest = matrix.largest
    let floor = tolerance * facts.largest
    var problems: [String] = []
    func problem(_ text: String) { if problems.count < 8 { problems.append(text) } }
    if w.lEtas.count != count || w.uRows.count != count { problem("\(count) pivots, \(w.lEtas.count) etas, \(w.uRows.count) U rows") }
    var rowStep = [Int](repeating: Int.max, count: m)
    var positionStep = [Int](repeating: Int.max, count: m)
    for (t, pivot) in w.pivots.enumerated() {
        let i = Int(pivot.row), j = Int(pivot.position)
        if rowStep[i] != Int.max { problem("row \(i) pivoted twice") }
        if positionStep[j] != Int.max { problem("position \(j) pivoted twice") }
        rowStep[i] = t
        positionStep[j] = t
        if !(pivot.value.magnitude > 0) || !pivot.value.isFinite { problem("pivot \(t) is \(pivot.value)") }
        if !(pivot.value.magnitude >= floor) { problem("pivot \(t) is \(pivot.value), below the floor \(floor)") }
    }
    for i in 0..<m where w.rowActive[i] != (rowStep[i] == Int.max) { problem("rowActive[\(i)]") }
    for p in 0..<m where w.positionActive[p] != (positionStep[p] == Int.max) { problem("positionActive[\(p)]") }
    if !w.positionQueue.isEmpty || !w.rowQueue.isEmpty { problem("a queue is not empty") }
    if !w.scatterLoaded.isEmpty { problem("the scatter is loaded") }
    guard w.lEtas.count == count, w.uRows.count == count else {
        facts.problems = problems
        return facts
    }

    var seen = [Int](repeating: -1, count: m)
    // terms[i]: the steps whose U row is in row i of B, with the multiplier.
    var terms = [[(step: Int, multiplier: Double)]](repeating: [], count: m)
    for t in 0..<count {
        let pivot = w.pivots[t]
        let eta = w.lEtas[t]
        if eta.pivotRow != pivot.row { problem("eta \(t) names row \(eta.pivotRow) for the pivot row \(pivot.row)") }
        if eta.rows.count != eta.multipliers.count { problem("eta \(t): rows and multipliers") }
        var own = 0
        for entry in w.uRows[t] {
            let p = Int(entry.position)
            if seen[p] == t { problem("U row \(t) holds position \(p) twice") }
            seen[p] = t
            if entry.position == pivot.position {
                own += 1
                if entry.value != pivot.value { problem("U row \(t): its pivot is \(entry.value), not \(pivot.value)") }
            } else if positionStep[p] < t {
                problem("U row \(t) holds position \(p), pivoted at step \(positionStep[p])")
            }
            if !entry.value.isFinite { problem("U row \(t) holds \(entry.value)") }
        }
        if own != 1 { problem("U row \(t) holds its pivot \(own) times") }
        terms[Int(pivot.row)].append((t, 1))
        var largestMultiplier = 0.0
        for (k, multiplier) in zip(eta.rows, eta.multipliers) {
            let row = Int(k)
            if rowStep[row] <= t { problem("eta \(t) names row \(row), pivoted at step \(rowStep[row])") }
            if !multiplier.isFinite { problem("eta \(t): multiplier \(multiplier)") }
            if let last = terms[row].last, last.step == t { problem("eta \(t) names row \(row) twice") }
            terms[row].append((t, multiplier))
            largestMultiplier = max(largestMultiplier, multiplier.magnitude)
        }
        if w.uRows[t].count > 1 {
            facts.stepMultiplier = max(facts.stepMultiplier, largestMultiplier)
        } else {
            facts.singletonMultiplier = max(facts.singletonMultiplier, largestMultiplier)
        }
    }

    // B by rows.
    var rows = [[(position: Int, value: Double)]](repeating: [], count: m)
    for p in 0..<m {
        for entry in matrix.columns[p] { rows[entry.row].append((p, entry.value)) }
    }
    var sum = [Double](repeating: 0, count: m)
    var touched: [Int] = []
    var marked = [Bool](repeating: false, count: m)
    for i in 0..<m {
        func add(_ p: Int, _ value: Double) {
            if !marked[p] {
                marked[p] = true
                touched.append(p)
            }
            sum[p] += value
        }
        for (t, multiplier) in terms[i] {
            for entry in w.uRows[t] { add(Int(entry.position), multiplier * entry.value) }
        }
        for entry in w.rows[i] {
            add(Int(entry.position), entry.value)
            facts.activeLeft += 1
            if !w.rowActive[i] || !w.positionActive[Int(entry.position)] { problem("an entry is left in pivoted row \(i) or position \(entry.position)") }
            if entry.value.magnitude >= floor && entry.value.isFinite && entry.value != 0 { facts.usableLeft += 1 }
        }
        for (p, value) in rows[i] { add(p, -value) }
        for p in touched {
            let difference = sum[p].magnitude
            if difference.isNaN || difference > facts.miss { facts.miss = difference.isNaN ? .infinity : difference }
            sum[p] = 0
            marked[p] = false
        }
        touched.removeAll(keepingCapacity: true)
    }
    facts.problems = problems
    return facts
}

private struct G4Replayed {
    var problems: [String] = []
    /// The sum of the values dropped at each place (row · m + position), signed.
    var dropped: [Double]
    var drops = 0
    var positionSingletons = 0
    var rowSingletons = 0
    var searched = 0
    /// The smallest |pivot| / (largest of its position) among the searched pivots.
    var weakest = Double.infinity
}

/// The factorization written a second time, dense, with the pivots the workspace took: for
/// every pivot the value, the U row and every multiplier must be the bits of a dense
/// elimination that subtracts `multiplier · (pivot row)` entry by entry and leaves out a
/// result that is zero or below the drop tolerance. With it: a pivot that is no singleton is
/// at least the threshold times the largest entry of its position, and is taken only when no
/// usable singleton is left (positions before rows); and what the workspace leaves active,
/// with both counts, is what the dense elimination leaves. `dropped` is E8 (c)'s account.
private func g4Replay(
    _ w: G4Workspace, _ b: [Double], threshold: Double = 0.1, drop: Double = 1e-14, floor: Double
) -> G4Replayed {
    let m = w.m
    var a = b
    var out = G4Replayed(dropped: [Double](repeating: 0, count: m * m))
    func problem(_ text: String) { if out.problems.count < 8 { out.problems.append(text) } }
    var rowActive = [Bool](repeating: true, count: m)
    var positionActive = [Bool](repeating: true, count: m)
    var rowCount = [Int](repeating: 0, count: m)
    var colCount = [Int](repeating: 0, count: m)
    for i in 0..<m {
        for p in 0..<m where a[i * m + p] != 0 {
            rowCount[i] += 1
            colCount[p] += 1
        }
    }
    func usable(_ value: Double) -> Bool { value.magnitude > 0 && value.magnitude >= floor && value.magnitude < .infinity }
    func usablePositionSingleton() -> Int? {
        for q in 0..<m where positionActive[q] && colCount[q] == 1 {
            for k in 0..<m where rowActive[k] && a[k * m + q] != 0 && usable(a[k * m + q]) { return q }
        }
        return nil
    }
    func usableRowSingleton() -> Int? {
        for k in 0..<m where rowActive[k] && rowCount[k] == 1 {
            for q in 0..<m where positionActive[q] && a[k * m + q] != 0 && usable(a[k * m + q]) { return k }
        }
        return nil
    }
    for t in 0..<w.pivots.count {
        let i = Int(w.pivots[t].row), j = Int(w.pivots[t].position)
        guard rowActive[i], positionActive[j] else {
            problem("step \(t): its row or its position was pivoted before")
            break
        }
        let pivot = a[i * m + j]
        if pivot.bitPattern != w.pivots[t].value.bitPattern { problem("step \(t): pivot \(w.pivots[t].value), the dense elimination has \(pivot)") }
        if !usable(pivot) { problem("step \(t): the pivot \(pivot) is not usable") }
        if colCount[j] == 1 {
            out.positionSingletons += 1
        } else {
            if let q = usablePositionSingleton() { problem("step \(t): position \(q) was a usable singleton and was not taken first") }
            if rowCount[i] == 1 {
                out.rowSingletons += 1
            } else {
                if let k = usableRowSingleton() { problem("step \(t): row \(k) was a usable singleton and was not taken first") }
                out.searched += 1
                var columnMax = 0.0
                for k in 0..<m where rowActive[k] { columnMax = max(columnMax, a[k * m + j].magnitude) }
                if !(pivot.magnitude >= threshold * columnMax) { problem("step \(t): the pivot \(pivot) is below the threshold of its position, largest \(columnMax)") }
                out.weakest = min(out.weakest, pivot.magnitude / columnMax)
            }
        }
        var expectedU: [Int] = []
        for q in 0..<m where positionActive[q] && a[i * m + q] != 0 { expectedU.append(q) }
        let actualU = w.uRows[t].sorted { $0.position < $1.position }
        if actualU.map({ Int($0.position) }) != expectedU || actualU.map(\.value.bitPattern) != expectedU.map({ a[i * m + $0].bitPattern }) {
            problem("step \(t): the U row is not the pivot row of the dense elimination")
        }
        var given: [Int: Double] = [:]
        for (k, multiplier) in zip(w.lEtas[t].rows, w.lEtas[t].multipliers) {
            if given[Int(k)] != nil { problem("step \(t): the eta names row \(k) twice") }
            given[Int(k)] = multiplier
        }
        var expectedRows = 0
        for k in 0..<m where rowActive[k] && k != i && a[k * m + j] != 0 {
            expectedRows += 1
            let multiplier = a[k * m + j] / pivot
            if given[k]?.bitPattern != multiplier.bitPattern { problem("step \(t): the multiplier of row \(k) is \(String(describing: given[k])), not \(multiplier)") }
            a[k * m + j] = 0
            rowCount[k] -= 1
            colCount[j] -= 1
            for q in expectedU where q != j {
                let old = a[k * m + q]
                let value = old != 0 ? old - multiplier * a[i * m + q] : -multiplier * a[i * m + q]
                if value == 0 || value.magnitude < drop {
                    if old != 0 {
                        rowCount[k] -= 1
                        colCount[q] -= 1
                    }
                    if old != 0 || value != 0 { out.drops += 1 }
                    out.dropped[k * m + q] += value
                    a[k * m + q] = 0
                } else {
                    if old == 0 {
                        rowCount[k] += 1
                        colCount[q] += 1
                    }
                    a[k * m + q] = value
                }
            }
        }
        if expectedRows != given.count { problem("step \(t): the eta names \(given.count) rows, the position holds \(expectedRows)") }
        for q in expectedU {
            a[i * m + q] = 0
            colCount[q] -= 1
        }
        rowCount[i] = 0
        rowActive[i] = false
        positionActive[j] = false
    }
    // What is left.
    let left = w.denseMatrix()
    var different = 0
    for i in 0..<m {
        for p in 0..<m where !(left[i][p] == a[i * m + p]) { different += 1 }
    }
    if different > 0 { problem("\(different) places of the active matrix are not those of the dense elimination") }
    if w.rowCount != rowCount || w.colCount != colCount { problem("the counts are not those of the dense elimination") }
    return out
}

/// B − L·U − (what is left active), dense, place by place, against the account of the drops:
/// the largest |B − L·U − active| (the miss), and the largest of
/// |B − L·U − active − dropped| / (2⁻⁵² · (|B| + |L|·|U| + |active|)), the miss that the drops
/// do not explain in units of the rounding of one operation (0 where both are 0).
private func g4DenseMiss(_ w: G4Workspace, _ b: [Double], dropped: [Double]) -> (miss: Double, unexplained: Double) {
    let m = w.m
    var product = [Double](repeating: 0, count: m * m)
    var magnitude = [Double](repeating: 0, count: m * m)
    for t in w.pivots.indices {
        let own = Int(w.pivots[t].row)
        for entry in w.uRows[t] {
            let p = Int(entry.position)
            product[own * m + p] += entry.value
            magnitude[own * m + p] += entry.value.magnitude
            for (k, multiplier) in zip(w.lEtas[t].rows, w.lEtas[t].multipliers) {
                product[Int(k) * m + p] += multiplier * entry.value
                magnitude[Int(k) * m + p] += (multiplier * entry.value).magnitude
            }
        }
    }
    let left = w.denseMatrix()
    var miss = 0.0
    var unexplained = 0.0
    let ulp = 0x1p-52
    for i in 0..<m {
        for p in 0..<m {
            let residual = b[i * m + p] - product[i * m + p] - left[i][p]
            miss = max(miss, residual.magnitude)
            let beyond = (residual - dropped[i * m + p]).magnitude
            let scale = ulp * (b[i * m + p].magnitude + magnitude[i * m + p] + left[i][p].magnitude)
            if beyond > 0 { unexplained = max(unexplained, scale > 0 ? beyond / scale : .infinity) }
        }
    }
    return (miss, unexplained)
}

/// The rank by the rule of §5.2, by code of the reviewer's own: a dense elimination with
/// complete pivoting. `exact` counts the pivots before the first one below the floor, `high`
/// those before the first below 100 times the floor, `low` those before the first below a
/// hundredth of it: where `high` and `low` agree the rank does not hang on the tolerance.
private func g4Rank(_ b: [Double], m: Int, floor: Double) -> (high: Int, exact: Int, low: Int) {
    var a = b
    var rowFree = [Bool](repeating: true, count: m)
    var colFree = [Bool](repeating: true, count: m)
    var magnitudes: [Double] = []
    a.withUnsafeMutableBufferPointer { a in
        rowFree.withUnsafeMutableBufferPointer { rowFree in
            colFree.withUnsafeMutableBufferPointer { colFree in
                for _ in 0..<m {
                    var best = 0.0
                    var bi = -1
                    var bj = -1
                    for i in 0..<m where rowFree[i] {
                        for p in 0..<m where colFree[p] {
                            let v = a[i * m + p].magnitude
                            if v > best {
                                best = v
                                bi = i
                                bj = p
                            }
                        }
                    }
                    if bi < 0 || best < floor / 100 { break }
                    magnitudes.append(best)
                    rowFree[bi] = false
                    colFree[bj] = false
                    let pivot = a[bi * m + bj]
                    for i in 0..<m where rowFree[i] {
                        let factor = a[i * m + bj] / pivot
                        if factor == 0 { continue }
                        for p in 0..<m where colFree[p] { a[i * m + p] -= factor * a[bi * m + p] }
                    }
                }
            }
        }
    }
    let high = magnitudes.firstIndex { $0 < floor * 100 } ?? magnitudes.count
    let exact = magnitudes.firstIndex { $0 < floor } ?? magnitudes.count
    return (high, exact, magnitudes.count)
}

/// B·x = rhs and Bᵀ·w = c through the reviewer's own dense expansion of the factors: L and U
/// as m × m matrices in the pivot order, a forward and a back substitution. For m pivots.
private func g4Solve(_ w: G4Workspace, _ rhs: [Double], transposed: Bool = false) -> [Double] {
    let m = w.m
    precondition(w.pivots.count == m)
    var rowPlace = [Int](repeating: -1, count: m)
    var positionPlace = [Int](repeating: -1, count: m)
    for (t, pivot) in w.pivots.enumerated() {
        rowPlace[Int(pivot.row)] = t
        positionPlace[Int(pivot.position)] = t
    }
    var l = [Double](repeating: 0, count: m * m)
    var u = [Double](repeating: 0, count: m * m)
    for t in 0..<m {
        l[t * m + t] = 1
        for (k, multiplier) in zip(w.lEtas[t].rows, w.lEtas[t].multipliers) { l[rowPlace[Int(k)] * m + t] += multiplier }
        for entry in w.uRows[t] { u[t * m + positionPlace[Int(entry.position)]] += entry.value }
    }
    var result = [Double](repeating: 0, count: m)
    if !transposed {
        var y = (0..<m).map { rhs[Int(w.pivots[$0].row)] }
        for t in 0..<m {
            for s in (t + 1)..<m where l[s * m + t] != 0 { y[s] -= l[s * m + t] * y[t] }
        }
        for t in stride(from: m - 1, through: 0, by: -1) {
            var sum = y[t]
            for q in (t + 1)..<m where u[t * m + q] != 0 { sum -= u[t * m + q] * y[q] }
            y[t] = sum / u[t * m + t]
        }
        for t in 0..<m { result[Int(w.pivots[t].position)] = y[t] }
    } else {
        var v = (0..<m).map { rhs[Int(w.pivots[$0].position)] }
        for t in 0..<m {
            var sum = v[t]
            for s in 0..<t where u[s * m + t] != 0 { sum -= u[s * m + t] * v[s] }
            v[t] = sum / u[t * m + t]
        }
        for t in stride(from: m - 1, through: 0, by: -1) {
            var sum = v[t]
            for s in (t + 1)..<m where l[s * m + t] != 0 { sum -= l[s * m + t] * v[s] }
            v[t] = sum
        }
        for t in 0..<m { result[Int(w.pivots[t].row)] = v[t] }
    }
    return result
}

/// The largest entry of |L|·|U| over the largest entry of B: the growth of the factors.
private func g4Growth(_ w: G4Workspace, _ matrix: G4Matrix) -> Double {
    var sum = [Double](repeating: 0, count: matrix.m * matrix.m)
    for t in w.pivots.indices {
        for entry in w.uRows[t] {
            let p = Int(entry.position)
            sum[Int(w.pivots[t].row) * matrix.m + p] += entry.value.magnitude
            for (k, multiplier) in zip(w.lEtas[t].rows, w.lEtas[t].multipliers) { sum[Int(k) * matrix.m + p] += (multiplier * entry.value).magnitude }
        }
    }
    return (sum.max() ?? 0) / max(matrix.largest, .leastNormalMagnitude)
}

private func g4DenseMatrix(_ matrix: G4Matrix) -> DenseMatrix {
    var dense = DenseMatrix(rows: matrix.m, cols: matrix.m)
    for p in 0..<matrix.m { for entry in matrix.columns[p] { dense[entry.row, p] = entry.value } }
    return dense
}

/// ‖B·x − rhs‖∞ / (‖B‖∞ ‖x‖∞ + ‖rhs‖∞): the backward error of a solve.
private func g4BackwardError(_ dense: DenseMatrix, _ x: [Double], _ rhs: [Double], transposed: Bool = false) -> Double {
    let product = transposed ? dense.multiplyTranspose(x) : dense.multiply(x)
    let source = transposed ? dense.transposed() : dense
    var norm = 0.0
    for i in 0..<source.rows {
        var sum = 0.0
        for p in 0..<source.cols { sum += source[i, p].magnitude }
        norm = max(norm, sum)
    }
    let xNorm = x.reduce(0) { max($0, $1.magnitude) }
    let rhsNorm = rhs.reduce(0) { max($0, $1.magnitude) }
    let scale = norm * xNorm + rhsNorm
    if !xNorm.isFinite || x.contains(where: { $0.isNaN }) { return .infinity }
    return scale > 0 ? maxDifference(product, rhs) / scale : 0
}

/// The factors without the order of the pivots or the order inside an eta or a U row: one
/// line per pivot, by bit pattern, sorted. `position` renames the positions.
private func g4Lines(_ w: G4Workspace, position: (Int32) -> Int32 = { $0 }) -> [String] {
    w.pivots.indices.map { t in
        let eta = zip(w.lEtas[t].rows, w.lEtas[t].multipliers).sorted { $0.0 < $1.0 }.map { "\($0.0):\($0.1.bitPattern)" }
        let u = w.uRows[t].map { (position($0.position), $0.value.bitPattern) }.sorted { $0.0 < $1.0 }.map { "\($0.0):\($0.1)" }
        return "\(w.pivots[t].row) \(position(w.pivots[t].position)) \(w.pivots[t].value.bitPattern) \(eta) \(u)"
    }.sorted()
}

// MARK: - The family

private enum G4Defect: String, CaseIterable { case twice, emptyColumn, emptyRow, dependent, nearly, hall }

/// A matrix made singular: a column named twice, a position or a row with no entry, a column
/// that is twice another minus a third, a column that is another but for 1e-13 of one entry,
/// three positions with entries in two rows only.
private func g4Singular(_ matrix: G4Matrix, _ defect: G4Defect, seed: UInt64) -> G4Matrix {
    var rng = G4Random(seed)
    var out = matrix
    let m = matrix.m
    out.label = "\(defect.rawValue) of \(matrix.label)"
    let a = rng.below(m)
    let b = (a + 1 + rng.below(m - 1)) % m
    switch defect {
    case .twice:
        out.columns[b] = out.columns[a]
    case .emptyColumn:
        out.columns[b] = []
    case .emptyRow:
        for p in 0..<m { out.columns[p].removeAll { $0.row == a } }
    case .dependent:
        let c = m > 2 ? (b + 1 + rng.below(m - 2)) % m : a
        var sum: [Int: Double] = [:]
        for entry in out.columns[a] { sum[entry.row, default: 0] += 2 * entry.value }
        if c != a && c != b { for entry in out.columns[c] { sum[entry.row, default: 0] -= entry.value } }
        out.columns[b] = sum.filter { $0.value != 0 }.map { (row: $0.key, value: $0.value) }.sorted { $0.row < $1.row }
    case .nearly:
        out.columns[b] = out.columns[a]
        if !out.columns[b].isEmpty {
            let k = rng.below(out.columns[b].count)
            out.columns[b][k].value *= 1 + 1e-13
        }
    case .hall:
        let c = m > 2 ? (b + 1 + rng.below(m - 2)) % m : a
        let rows = [rng.below(m), rng.below(m)].sorted()
        for p in Set([a, b, c]) {
            var entries: [(row: Int, value: Double)] = []
            for row in Set(rows).sorted() { entries.append((row, rng.sign() * rng.between(0.5, 2))) }
            out.columns[p] = entries
        }
    }
    return out
}

/// The shapes of the family: orders 1 to 144, every kind of value, with and without a
/// nucleus (sparse, filling, dense; dominant or not), with and without long rows.
private func g4Shapes() -> [G4Shape] {
    var shapes: [G4Shape] = []
    var pick = G4Random(4242)
    let orders = [1, 2, 3, 5, 8, 13, 21, 34, 55, 89, 144]
    for round in 0..<6 {
        for m in orders {
            var shape = G4Shape(m: m, nucleus: 0, seed: UInt64(77_000 + shapes.count))
            shape.nucleus = [0, m / 4, m / 2, m, m / 3, (2 * m) / 3][(round + pick.below(2)) % 6]
            shape.rowShare = [0.4, 0.2, 0.6, 0.5, 0.8, 0][pick.below(6)]
            shape.logicalShare = [0.5, 0.9, 0.1, 0.3][pick.below(4)]
            shape.nucleusExtra = [2, 4, 1, Double(m), 6, 0.5][pick.below(6)]
            shape.dominant = pick.below(3) != 0
            shape.values = [.unit, .coefficients, .mixed][pick.below(3)]
            shape.long = [.none, .early, .nucleus, .late][pick.below(4)]
            shape.longRows = shape.long == .none ? 0 : 1 + pick.below(3)
            shape.longShare = [0.3, 0.6, 1][pick.below(3)]
            shapes.append(shape)
        }
    }
    return shapes
}

// MARK: - Findings

@Suite struct ReviewLU04GroupFindingTests {
    /// Medium. B = [[1, 2e6], [2e-6, 1]] is [[1, 2], [2, 1]] (condition number 3) with row 1
    /// times 1e-6 and position 1 times 1e6. `DenseLUBasis`, which the sparse factorization
    /// is to replace (LU-08), factors it with the pivots 1 and −3. `factorize` at the defaults
    /// takes 2e6 first (the larger of two candidates with the same Markowitz count) and then
    /// finds 1.5e-6 below its floor, 1e-11 · 2e6 = 2e-5: 1 pivot of 2, a basis reported
    /// singular. The floor is relative to the largest entry of B (§5.2), so what is left of a
    /// position of small entries is refused whatever its own scale; among 210 LP-like bases
    /// with magnitudes from 1e-6 to 1e6 the review saw 10 end short, 8 of them factored by
    /// `DenseLUBasis`, and none with every position scaled to a largest entry of 1.
    @Test func aWellConditionedBasisOfSpreadMagnitudesIsFactoredAsTheDenseBasisFactorsIt() {
        let matrix = G4Matrix(label: "spread", m: 2, columns: [[(0, 1), (1, 2e-6)], [(0, 2e6), (1, 1)]])
        #expect(g4Factorized(matrix).pivots.count == 2)
    }
}

// MARK: - Confirmations

@Suite struct ReviewLU04GroupConfirmationTests {
    /// Point 1, the factors end to end, on LP-like bases of the reviewer's own, built through
    /// `init(basic:lp:)` (logical columns, stored zeros in every second basis): the records
    /// are what LU-05 will read (`g4Facts`); the whole factorization is the dense elimination
    /// with the same pivots, bit for bit, the threshold holds at every searched pivot and no
    /// usable singleton is ever left to the search (`g4Replay`); the factors miss B by the
    /// drops and by rounding, nothing else; a multiplier of a step that updates is at most
    /// 1 / threshold (a row singleton's is not bounded: it updates nothing); the count is the
    /// rank by the rule, by a dense elimination with complete pivoting of the reviewer's own,
    /// wherever that rank does not hang on the tolerance, and lies between its two ranks
    /// where it does; a count short of m is short under complete pivoting with the same floor.
    @Test func theFactorsOfTheReviewersBasesAreTheDenseEliminationWithTheSamePivots() {
        var complete = 0, short = 0, ambiguous = 0, withNucleus = 0, withDrops = 0, searched = 0
        var worstMiss = 0.0, worstUnexplained = 0.0, worstStep = 0.0, worstSingleton = 0.0, weakest = Double.infinity
        var falseSingular: [String] = [], falseComplete: [String] = [], shortOnes: [String] = []
        for (index, shape) in g4Shapes().enumerated() {
            let matrix = g4LPLike(shape)
            let m = matrix.m
            let w = g4Factorized(matrix, storedZeros: index % 2 == 1)
            let facts = g4Facts(w, matrix)
            #expect(facts.problems == [], "\(matrix.label)")
            let floor = 1e-11 * facts.largest
            let b = matrix.dense
            let replayed = g4Replay(w, b, floor: floor)
            #expect(replayed.problems == [], "\(matrix.label)")
            let (miss, unexplained) = g4DenseMiss(w, b, dropped: replayed.dropped)
            #expect(unexplained <= 4 * Double(facts.count + 1), "\(matrix.label): \(unexplained) units of rounding beyond the drops")
            #expect(facts.stepMultiplier <= 10 * (1 + 1e-15), "\(matrix.label): multiplier \(facts.stepMultiplier)")
            let rank = g4Rank(b, m: m, floor: floor)
            if rank.high != rank.low { ambiguous += 1 }
            if facts.count < rank.high { falseSingular.append("\(matrix.label): \(facts.count) pivots, rank \(rank.high) to \(rank.low)") }
            if facts.count > rank.low { falseComplete.append("\(matrix.label): \(facts.count) pivots, rank \(rank.high) to \(rank.low)") }
            if facts.count == m { complete += 1 } else {
                short += 1
                #expect(facts.usableLeft == 0, "\(matrix.label): \(facts.usableLeft) usable entries left with \(facts.count) pivots of \(m)")
                #expect(rank.exact < m, "\(matrix.label): complete pivoting with the same floor takes \(rank.exact) pivots of \(m)")
                let (lp, basic) = g4Problem(matrix)
                var basis = DenseLUBasis()
                var refused = false
                do { try basis.refactor(basic: basic, lp: lp) } catch { refused = true }
                shortOnes.append("\(matrix.label): \(facts.count) of \(m), complete pivoting \(rank.exact), DenseLUBasis \(refused ? "refuses" : "factors")")
            }
            if replayed.searched > 0 { withNucleus += 1 }
            if replayed.drops > 0 { withDrops += 1 }
            searched += replayed.searched
            worstMiss = max(worstMiss, miss / facts.largest)
            worstUnexplained = max(worstUnexplained, unexplained / Double(facts.count + 1))
            worstStep = max(worstStep, facts.stepMultiplier)
            worstSingleton = max(worstSingleton, facts.singletonMultiplier)
            weakest = min(weakest, replayed.weakest)
        }
        #expect(falseSingular == [], "short of the rank by the rule")
        #expect(falseComplete == [], "more pivots than the rank by the rule")
        #expect(complete >= 40 && withNucleus >= 25 && withDrops >= 5, "\(complete) complete, \(withNucleus) with a nucleus, \(withDrops) with drops")
        print(
            "G4 family: \(complete) complete, \(short) short, \(ambiguous) with a rank that hangs on the tolerance, \(withNucleus) with a nucleus "
                + "(\(searched) searched pivots, weakest \(weakest) of its position), \(withDrops) with drops; miss \(worstMiss) of the largest entry, "
                + "\(worstUnexplained) (count + 1) units of rounding beyond the drops; multipliers \(worstStep) in steps, \(worstSingleton) in row singletons; short: \(shortOnes)")
    }
}

/// Seconds of processor time of this thread: a loaded machine does not count.
private func g4ThreadSeconds() -> Double {
    Double(clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID)) / 1e9
}

/// A matrix of the group's own kind (`matrixLP`, then `mixedBasis`), as `randomSparseFamily()`
/// of `SparseLUTests` builds its 40: the same sizes, densities, shares and seeds.
private func g4GroupFamily() -> [G4Matrix] {
    let shares = [1.0, 0.7, 0.4, 0.1]
    var family: [G4Matrix] = []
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
        let seed = UInt64(46_000 + k)
        let lp = matrixLP(rows: m, density: densities[k % 2], seed: seed)
        let basic = mixedBasis(lp, structural: shares[(k / 2) % 4], seed: seed &+ 7)
        family.append(g4Matrix(basic: basic, lp: lp, label: "group family seed \(seed) m=\(m)"))
    }
    return family
}

/// The basis matrix of a problem, by columns.
private func g4Matrix(basic: [Int32], lp: CompiledLP, label: String) -> G4Matrix {
    var columns = [[(row: Int, value: Double)]](repeating: [], count: lp.m)
    for (p, column) in basic.enumerated() {
        let j = Int(column)
        if j >= lp.n {
            columns[p] = [(j - lp.n, -1)]
        } else {
            for k in lp.a.range(ofColumn: j) where lp.a.values[k] != 0 { columns[p].append((Int(lp.a.rowIndex[k]), lp.a.values[k])) }
        }
    }
    return G4Matrix(label: label, m: lp.m, columns: columns)
}

/// The 48 LP-like bases of the review of step 5 (`theCountIsMWhereTheDenseFactorizationSaysNonsingular`),
/// built by the same text: 7 of them are refused by `DenseLUBasis` and factored by the
/// sparse code, and the review of step 5 left them to this one.
private func g4StepFiveBases() -> [(label: String, basic: [Int32], lp: CompiledLP)] {
    func problem(_ m: Int, _ n: Int, _ entries: [(row: Int, col: Int, value: Double)]) -> CompiledLP {
        CompiledLP(
            a: SparseCSC.fromTriplets(rows: m, cols: n, entries), c: [Double](repeating: 0, count: n),
            xl: [Double](repeating: 0, count: n), xu: [Double](repeating: .infinity, count: n),
            rl: [Double](repeating: 0, count: m), ru: [Double](repeating: 1, count: m))
    }
    var cases: [(label: String, basic: [Int32], lp: CompiledLP)] = []
    for trial in 0..<48 {
        var rng = SeededGenerator(seed: UInt64(5_000 + trial))
        let m = [10, 30, 60, 90][trial % 4]
        let matched = trial % 3 != 0
        var entries: [(row: Int, col: Int, value: Double)] = []
        let coefficients: [Double] = [1, 1, 1, -1, -1, 2, 5, -10, 100, 0.01, 1e4, 1e-4]
        for j in 0..<m {
            if j != 0 || !matched { entries.append((0, j, rng.uniform(in: 1...50))) }
            if rng.chance(0.5) && (j != 1 || !matched) { entries.append((1, j, 1)) }
            if matched { entries.append((j, j, [1.0, -1, 3, 0.01, 1e4][rng.integer(in: 0...4)])) }
            var rows = Set<Int>()
            for _ in 0..<rng.integer(in: 1...4) { rows.insert(rng.integer(in: 2...(m - 1))) }
            for i in rows.sorted() where i != j || !matched { entries.append((i, j, coefficients[rng.integer(in: 0...11)])) }
        }
        if matched {
            let basic = (0..<m).map { Int32(rng.chance([0, 0.6, 0.3][trial % 3]) ? m + $0 : $0) }
            cases.append(("step 5 LP-like \(trial) m=\(m)", basic.shuffled(using: &rng), problem(m, m, entries)))
            continue
        }
        let logicals = Array(0..<m).shuffled(using: &rng).prefix(m * [2, 5, 7][trial % 3] / 10).map { Int32(m + $0) }
        let structurals = Array(0..<m).shuffled(using: &rng).prefix(m - logicals.count).map { Int32($0) }
        cases.append(("step 5 LP-like \(trial) m=\(m)", (Array(logicals) + structurals).shuffled(using: &rng), problem(m, m, entries)))
    }
    return cases
}

/// One solve each way through the reviewer's expansion of the factors and through `DenseLU`
/// of the package, for a right-hand side B·x with x in [−1, 1]: the largest difference of the
/// two solutions over the largest of the dense one, the condition estimate, and both
/// backward errors.
private func g4CompareSolves(_ w: G4Workspace, _ matrix: G4Matrix, seed: UInt64) -> (difference: Double, condition: Double, sparse: Double, dense: Double)? {
    let m = matrix.m
    let dense = g4DenseMatrix(matrix)
    guard m > 0, let lu = try? DenseLU(dense) else { return nil }
    var rng = G4Random(seed)
    let x = (0..<m).map { _ in rng.between(-1, 1) }
    var worst = (difference: 0.0, condition: lu.conditionEstimate() ?? .infinity, sparse: 0.0, dense: 0.0)
    for transposed in [false, true] {
        let rhs = transposed ? dense.multiplyTranspose(x) : dense.multiply(x)
        let mine = g4Solve(w, rhs, transposed: transposed)
        var theirs = rhs
        lu.solve(&theirs, transpose: transposed)
        let scale = theirs.reduce(0) { max($0, $1.magnitude) }
        let difference = mine.contains(where: { !$0.isFinite }) ? Double.infinity : maxDifference(mine, theirs) / max(scale, .leastNormalMagnitude)
        worst.difference = max(worst.difference, difference)
        worst.sparse = max(worst.sparse, g4BackwardError(dense, mine, rhs, transposed: transposed))
        worst.dense = max(worst.dense, g4BackwardError(dense, theirs, rhs, transposed: transposed))
    }
    return worst
}

extension ReviewLU04GroupConfirmationTests {
    /// Point 1, short of m. Bases of the family made singular six ways (a column named twice,
    /// a position or a row with no entry, a dependent column, a column that is another but
    /// for 1e-13 of one entry, three positions in two rows): the records and the replay as
    /// for the complete ones; the count is the rank by the rule where the rank does not hang
    /// on the tolerance; nothing usable is left; and the pivots taken are a partial
    /// factorization LU-06 can repair from: the positions left, replaced by the logical
    /// columns of the rows left (ascending, paired in order), give a basis that factors (at
    /// once; a basis of mixed magnitudes may need a second round, and the review saw 1 such
    /// among 626 in a wider run).
    @Test func aCountShortOfMIsTheRankByTheRuleAndTheRepairFactors() {
        var cases = 0, shortOnes = 0, ambiguous = 0, repaired = 0
        var falseSingular: [String] = [], falseComplete: [String] = [], notRepaired: [String] = []
        let shapes = g4Shapes().filter { $0.m >= 5 && $0.m <= 89 }
        for (index, shape) in shapes.enumerated() where index % 2 == 0 {
            let base = g4LPLike(shape)
            for defect in G4Defect.allCases {
                let matrix = g4Singular(base, defect, seed: UInt64(9_000 + index))
                let m = matrix.m
                cases += 1
                let w = g4Factorized(matrix)
                let facts = g4Facts(w, matrix)
                #expect(facts.problems == [], "\(matrix.label)")
                let floor = 1e-11 * facts.largest
                let b = matrix.dense
                let replayed = g4Replay(w, b, floor: floor)
                #expect(replayed.problems == [], "\(matrix.label)")
                let (_, unexplained) = g4DenseMiss(w, b, dropped: replayed.dropped)
                #expect(unexplained <= 4 * Double(facts.count + 1), "\(matrix.label): \(unexplained) units of rounding beyond the drops")
                #expect(facts.stepMultiplier <= 10 * (1 + 1e-15), "\(matrix.label): multiplier \(facts.stepMultiplier)")
                let rank = g4Rank(b, m: m, floor: floor)
                if rank.high != rank.low { ambiguous += 1 }
                if facts.count < rank.high { falseSingular.append("\(matrix.label): \(facts.count) pivots, rank \(rank.high) to \(rank.low)") }
                if facts.count > rank.low { falseComplete.append("\(matrix.label): \(facts.count) pivots, rank \(rank.high) to \(rank.low)") }
                guard facts.count < m else { continue }
                shortOnes += 1
                #expect(facts.usableLeft == 0, "\(matrix.label): \(facts.usableLeft) usable entries left")
                #expect(rank.exact < m, "\(matrix.label): complete pivoting with the same floor takes \(rank.exact) pivots of \(m)")
                let positions = (0..<m).filter { w.positionActive[$0] }
                let rows = (0..<m).filter { w.rowActive[$0] }
                #expect(positions.count == m - facts.count && rows.count == m - facts.count, "\(matrix.label): as many rows as positions are left")
                var mended = matrix
                for (p, row) in zip(positions, rows) { mended.columns[p] = [(row, -1)] }
                let again = g4Factorized(mended)
                if again.pivots.count == m && g4Facts(again, mended).problems.isEmpty { repaired += 1 } else {
                    notRepaired.append("\(matrix.label): \(facts.count) of \(m), repaired \(again.pivots.count)")
                    #expect(shape.values == .mixed, "\(matrix.label): the repaired basis has \(again.pivots.count) pivots of \(m)")
                }
            }
        }
        #expect(falseSingular == [], "short of the rank by the rule")
        #expect(falseComplete == [], "more pivots than the rank by the rule")
        #expect(shortOnes >= 80, "\(shortOnes) of \(cases) short")
        print("G4 singular: \(cases) cases, \(shortOnes) short, \(ambiguous) with a rank that hangs on the tolerance, \(repaired) repaired at once, not repaired: \(notRepaired)")
    }

    /// Point 2. For every basis factored completely (the reviewer's and the 40 of the group's
    /// family) B·x = b and Bᵀ·w = c are solved through the reviewer's own dense expansion of
    /// the factors and by `DenseLU` of the package: the two solutions agree to the
    /// conditioning's allowance, and the backward error of the sparse factors is that of a
    /// stable factorization.
    @Test func theSolveThroughTheFactorsIsTheDenseSolveToTheConditioningsAllowance() {
        var compared = 0, refusedByDense = 0
        var worstRatio = 0.0, worstSparse = 0.0, worstDense = 0.0, worstLabel = "none", worstSparseLabel = "none", worstGrowth = 0.0
        var matrices = g4GroupFamily()
        let groups = matrices.count
        for shape in g4Shapes() { matrices.append(g4LPLike(shape)) }
        for (index, matrix) in matrices.enumerated() {
            let w = g4Factorized(matrix)
            guard w.pivots.count == matrix.m, let solves = g4CompareSolves(w, matrix, seed: UInt64(31_000 + index)) else { continue }
            compared += 1
            let (lp, basic) = g4Problem(matrix)
            var basis = DenseLUBasis()
            do { try basis.refactor(basic: basic, lp: lp) } catch { refusedByDense += 1 }
            // The allowance: the two solutions are each within about condition · ε of the truth.
            let allowance = 100 * Double(matrix.m) * solves.condition * 0x1p-52
            #expect(solves.difference <= allowance, "\(matrix.label): the solutions differ by \(solves.difference), condition \(solves.condition)")
            #expect(solves.sparse <= 1e-12, "\(matrix.label): backward error \(solves.sparse) through the sparse factors, \(solves.dense) through DenseLU")
            if index < groups { #expect(solves.difference <= 1e-10, "\(matrix.label): \(solves.difference)") }
            let ratio = solves.difference / (solves.condition * 0x1p-52)
            if ratio > worstRatio {
                worstRatio = ratio
                worstLabel = matrix.label
            }
            if solves.sparse > worstSparse {
                worstSparse = solves.sparse
                worstSparseLabel = "\(matrix.label), growth \(g4Growth(w, matrix))"
            }
            worstDense = max(worstDense, solves.dense)
            worstGrowth = max(worstGrowth, g4Growth(w, matrix))
        }
        #expect(compared >= 80, "\(compared) compared")
        print(
            "G4 solves: \(compared) bases, \(refusedByDense) of them refused by DenseLUBasis; the solutions differ by at most \(worstRatio) condition · ε (\(worstLabel)); "
                + "backward error \(worstSparse) through the sparse factors (\(worstSparseLabel)), \(worstDense) through DenseLU; growth at most \(worstGrowth)")
    }

    /// Point 2, the bases the review of step 5 left for this one: LP-like bases that
    /// `DenseLUBasis` refuses and the sparse code factors with m pivots. The factors are
    /// backward stable on them (the residual of a solve is that of `DenseLU`); what differs
    /// is the rule: `DenseLUBasis` compares the pivots of U with each other, §5.2 a position
    /// with the largest entry of B. LU-08 inherits bases with a condition number up to 1e17.
    @Test func theBasesTheDenseBasisRefusesAreFactoredBackwardStable() {
        var both = 0, sparseOnly = 0, denseOnly = 0, neither = 0
        var worstSparse = 0.0, worstDense = 0.0, smallest = Double.infinity, largest = 0.0
        for (index, (label, basic, lp)) in g4StepFiveBases().enumerated() {
            let matrix = g4Matrix(basic: basic, lp: lp, label: label)
            var w = G4Workspace(basic: basic, lp: lp)
            let count = w.factorize(pivotThreshold: 0.1, dropTolerance: 1e-14, singularityTolerance: 1e-11)
            var basis = DenseLUBasis()
            var refused = false
            do { try basis.refactor(basic: basic, lp: lp) } catch { refused = true }
            switch (count == lp.m, refused) {
            case (true, false): both += 1
            case (false, true): neither += 1
            case (false, false): denseOnly += 1
            case (true, true):
                sparseOnly += 1
                guard let solves = g4CompareSolves(w, matrix, seed: UInt64(41_000 + index)) else {
                    Issue.record("\(label): DenseLU finds an exact zero pivot")
                    continue
                }
                #expect(solves.sparse <= 1e-12, "\(label): backward error \(solves.sparse), condition \(solves.condition)")
                worstSparse = max(worstSparse, solves.sparse)
                worstDense = max(worstDense, solves.dense)
                smallest = min(smallest, solves.condition)
                largest = max(largest, solves.condition)
            }
        }
        #expect(denseOnly == 0, "short of m where DenseLUBasis factors")
        #expect(sparseOnly >= 1, "no basis is factored here and refused by DenseLUBasis")
        print(
            "G4 step 5's bases: \(both) factored by both, \(neither) by neither, \(sparseOnly) by the sparse code alone (condition \(smallest) to \(largest), "
                + "backward error \(worstSparse) against \(worstDense) of DenseLU), \(denseOnly) by DenseLUBasis alone")
    }

    /// Point 3, through `init(basic:lp:)`. (a) The structural columns of the problem in another
    /// order, the basis naming them back: the workspace is the same and so is every record,
    /// in order. (b) The entries of each column stored in another order: for a basis factored
    /// completely the same pivots, multipliers and U rows, value for value; for a singular one
    /// the same count and fill ratio (which rows and positions are left can change: F3).
    /// (c) The basis positions permuted and named back: another matrix for the tie rules of
    /// §5.2 (lower index), so only the count is the same.
    @Test func theFactorsDoNotDependOnTheOrderOfTheProblemsColumnsOrOfTheirEntries() {
        var complete = 0, singular = 0, singularWithOtherPivots = 0, singularWithOtherLeft = 0, singularWithOtherPositionsLeft = 0
        var permuted = 0, permutedWithOtherFactors = 0, permutedWithOtherCount: [String] = []
        var rng = G4Random(555)
        var matrices: [G4Matrix] = []
        for (index, shape) in g4Shapes().enumerated() {
            let base = g4LPLike(shape)
            matrices.append(base)
            if shape.m >= 5 && shape.m <= 55 { matrices.append(g4Singular(base, G4Defect.allCases[index % 6], seed: UInt64(9_500 + index))) }
        }
        func records(_ w: G4Workspace) -> [String] {
            w.pivots.indices.map { t in
                "\(w.pivots[t].row) \(w.pivots[t].position) \(w.pivots[t].value.bitPattern) \(w.lEtas[t].rows) \(w.lEtas[t].multipliers.map(\.bitPattern)) "
                    + "\(w.uRows[t].map(\.position)) \(w.uRows[t].map(\.value.bitPattern))"
            }
        }
        func factorized(_ problem: (lp: CompiledLP, basic: [Int32])) -> G4Workspace {
            var w = G4Workspace(basic: problem.basic, lp: problem.lp)
            _ = w.factorize(pivotThreshold: 0.1, dropTolerance: 1e-14, singularityTolerance: 1e-11)
            return w
        }
        for matrix in matrices {
            let m = matrix.m
            let reference = factorized(g4Problem(matrix))
            let count = reference.pivots.count
            // (a)
            var order = g4Columns(matrix).structural
            rng.shuffle(&order)
            let reordered = factorized(g4Problem(matrix, order: order))
            #expect(records(reordered) == records(reference) && reordered.fillRatio == reference.fillRatio, "\(matrix.label): the problem's columns in another order")
            // (b)
            for shuffle in 0..<3 {
                let mixed = factorized(g4Problem(matrix, order: order, shuffleEntries: UInt64(1_000 + shuffle)))
                #expect(mixed.pivots.count == count && mixed.fillRatio == reference.fillRatio, "\(matrix.label): \(mixed.pivots.count) pivots for \(count)")
                if count == m {
                    #expect(g4Lines(mixed) == g4Lines(reference), "\(matrix.label): other factors with the entries of the columns in another order")
                } else {
                    if g4Lines(mixed) != g4Lines(reference) { singularWithOtherPivots += 1 }
                    if mixed.rowActive != reference.rowActive { singularWithOtherLeft += 1 }
                    if mixed.positionActive != reference.positionActive { singularWithOtherPositionsLeft += 1 }
                }
            }
            if count == m { complete += 1 } else { singular += 1 }
            // (c)
            var image = Array(0..<m)
            rng.shuffle(&image)
            var moved = matrix
            for p in 0..<m { moved.columns[image[p]] = matrix.columns[p] }
            var back = [Int32](repeating: 0, count: m)
            for p in 0..<m { back[image[p]] = Int32(p) }
            let other = factorized(g4Problem(moved))
            permuted += 1
            if other.pivots.count != count { permutedWithOtherCount.append("\(matrix.label): \(other.pivots.count) for \(count)") }
            if g4Lines(other, position: { back[Int($0)] }) != g4Lines(reference) { permutedWithOtherFactors += 1 }
        }
        #expect(complete >= 40 && singular >= 15, "\(complete) complete, \(singular) singular")
        print(
            "G4 order: \(complete) complete and \(singular) short bases; entries in another order: \(singularWithOtherPivots) of \(3 * singular) short runs with other pivots, "
                + "\(singularWithOtherLeft) with other rows left, \(singularWithOtherPositionsLeft) with other positions left; positions permuted: \(permutedWithOtherFactors) of \(permuted) with other factors, other count: \(permutedWithOtherCount)")
    }

    /// The edges of point 1, through `init(basic:lp:)`: m = 0; 1 × 1 (a coefficient, a logical
    /// column, a stored zero alone); a basis with no entry; the all-logical basis; a structural
    /// column and a logical column each named twice by the basis.
    @Test func theEdgesFactorAsTheRuleSays() {
        func run(_ matrix: G4Matrix, storedZeros: Bool = false) -> (w: G4Workspace, facts: G4Facts) {
            let w = g4Factorized(matrix, storedZeros: storedZeros)
            return (w, g4Facts(w, matrix))
        }
        let none = run(G4Matrix(label: "m = 0", m: 0, columns: []))
        #expect(none.facts.count == 0 && none.facts.problems == [] && none.w.fillRatio == 1)
        let one = run(G4Matrix(label: "1 × 1", m: 1, columns: [[(0, -2.5)]]))
        #expect(one.facts.count == 1 && one.facts.problems == [] && one.w.pivots[0].value == -2.5 && one.w.fillRatio == 1)
        let logical = run(G4Matrix(label: "1 × 1 logical", m: 1, columns: [[(0, -1)]]))
        #expect(logical.facts.count == 1 && logical.w.pivots[0].value == -1 && logical.w.uRows[0].count == 1 && logical.w.lEtas[0].rows.isEmpty)
        // A stored zero alone: the one structural column of the problem stores 0 in row 0.
        let zeroProblem = CompiledLP(
            a: SparseCSC(rows: 1, cols: 1, colStart: [0, 1], rowIndex: [0], values: [0]), c: [0], xl: [0], xu: [1], rl: [0], ru: [1])
        var zero = G4Workspace(basic: [0], lp: zeroProblem)
        let zeroCount = zero.factorize(pivotThreshold: 0.1, dropTolerance: 1e-14, singularityTolerance: 1e-11)
        #expect(zeroCount == 0 && zero.fillRatio == 1 && zero.rowActive == [true] && zero.positionActive == [true])
        let empty = run(G4Matrix(label: "no entry", m: 4, columns: [[], [], [], []]))
        #expect(empty.facts.count == 0 && empty.facts.problems == [] && empty.w.fillRatio == 1)
        let logicals = run(G4Matrix(label: "all logical", m: 7, columns: [3, 0, 6, 1, 5, 2, 4].map { [($0, -1.0)] }))
        #expect(logicals.facts.count == 7 && logicals.facts.problems == [] && logicals.facts.miss == 0 && logicals.w.fillRatio == 1)
        #expect(logicals.w.lEtas.allSatisfy { $0.rows.isEmpty } && logicals.w.uRows.allSatisfy { $0.count == 1 })
        #expect(logicals.w.pivots.map(\.position) == [0, 1, 2, 3, 4, 5, 6] && logicals.w.pivots.map(\.row) == [3, 0, 6, 1, 5, 2, 4])

        // Named twice: the columns c0, c1, c0, e3, e3 of rank 3 in 5 rows. One position of
        // each pair is left, with the rows 1 and 4, and nothing usable is left active.
        let a = SparseCSC.fromTriplets(rows: 5, cols: 3, [(0, 0, 2), (1, 0, 1), (1, 1, 3), (2, 1, 1), (3, 2, 4), (4, 2, 1), (0, 2, 1)])
        let lp = CompiledLP(
            a: a, c: [0, 0, 0], xl: [0, 0, 0], xu: [1, 1, 1], rl: [Double](repeating: 0, count: 5), ru: [Double](repeating: 1, count: 5))
        let basic: [Int32] = [0, 1, 0, 6, 6]
        var twice = G4Workspace(basic: basic, lp: lp)
        let count = twice.factorize(pivotThreshold: 0.1, dropTolerance: 1e-14, singularityTolerance: 1e-11)
        let facts = g4Facts(twice, g4Matrix(basic: basic, lp: lp, label: "named twice"))
        #expect(count == 3 && facts.problems == [] && facts.miss == 0 && facts.usableLeft == 0 && facts.activeLeft == 0)
        #expect((0..<5).filter { twice.positionActive[$0] } == [2, 4], "one position of each pair is left")
        #expect((0..<5).filter { twice.rowActive[$0] } == [1, 4])
    }

    /// What the finding of this review rests on, and where it stops. The 2 × 2 of the finding:
    /// `DenseLUBasis` factors it and `DenseLU` solves it to rounding; complete pivoting with
    /// the floor of §5.2 takes 1 pivot, as `factorize` does: the count is the rule's, not an
    /// error of the elimination; with position 1 scaled to a largest entry of 1 the same
    /// matrix is factored. And on 60 LP-like bases with magnitudes from 1e-6 to 1e6: every
    /// one is factored once each position is scaled to a largest entry of 1, and one that is
    /// short as it stands is short under complete pivoting with the same floor too.
    @Test func aBasisOfSpreadMagnitudesIsShortByTheRuleAndFactoredOnceItsPositionsAreScaled() throws {
        let spread = G4Matrix(label: "spread", m: 2, columns: [[(0, 1), (1, 2e-6)], [(0, 2e6), (1, 1)]])
        let (lp, basic) = g4Problem(spread)
        var basis = DenseLUBasis()
        try basis.refactor(basic: basic, lp: lp)
        let dense = g4DenseMatrix(spread)
        let lu = try DenseLU(dense)
        let rhs = dense.multiply([0.75, -0.5])
        var x = rhs
        lu.solve(&x, transpose: false)
        #expect(maxDifference(x, [0.75, -0.5]) <= 1e-15)
        let w = g4Factorized(spread)
        #expect(w.pivots.count == 1 && w.pivots[0].value == 2e6)
        #expect(w.rows[1].map(\.value) == [2e-6 - (1 / 2e6) * 1], "what is left: 1.5e-6, below the floor 2e-5")
        #expect(g4Rank(spread.dense, m: 2, floor: 1e-11 * 2e6).exact == 1)
        let scaled = G4Matrix(label: "scaled", m: 2, columns: [[(0, 1), (1, 2e-6)], [(0, 1), (1, 0.5e-6)]])
        #expect(g4Factorized(scaled).pivots.count == 2)

        var pick = G4Random(99)
        var short = 0, shortFactoredByDense = 0
        for round in 0..<20 {
            for m in [8, 21, 55] {
                var shape = G4Shape(m: m, nucleus: 0, seed: UInt64(880_000 + round * 100 + m))
                shape.nucleus = [0, m / 4, m / 2, m, m / 3, (2 * m) / 3][pick.below(6)]
                shape.rowShare = [0.4, 0.2, 0.6, 0.5, 0.8, 0][pick.below(6)]
                shape.logicalShare = [0.5, 0.9, 0.1, 0.3][pick.below(4)]
                shape.nucleusExtra = [2, 4, 1, Double(m), 6, 0.5][pick.below(6)]
                shape.dominant = pick.below(3) != 0
                shape.values = .mixed
                let matrix = g4LPLike(shape)
                if g4Factorized(matrix).pivots.count < m {
                    short += 1
                    let exact = g4Rank(matrix.dense, m: m, floor: 1e-11 * matrix.largest).exact
                    #expect(exact < m, "\(matrix.label): complete pivoting with the same floor takes \(exact) of \(m)")
                    let (lp, basic) = g4Problem(matrix)
                    var other = DenseLUBasis()
                    if (try? other.refactor(basic: basic, lp: lp)) != nil { shortFactoredByDense += 1 }
                }
                var scaled = matrix
                for p in 0..<m {
                    let top = scaled.columns[p].reduce(0) { max($0, $1.value.magnitude) }
                    if scaled.columns[p].count > 1 || scaled.columns[p].first?.value != -1 {
                        for k in scaled.columns[p].indices { scaled.columns[p][k].value /= top }
                    }
                }
                let count = g4Factorized(scaled).pivots.count
                #expect(count == m, "\(matrix.label), every position scaled to 1: \(count) pivots of \(m)")
            }
        }
        print("G4 spread: of 60 bases of mixed magnitudes \(short) are short as they stand, \(shortFactoredByDense) of them factored by DenseLUBasis; none once the positions are scaled")
    }

    /// The floor of a pivot is the tolerance times the largest entry of B as built, also after
    /// a step has made an entry larger than that (§5.2: "the largest entry of B"). The step on
    /// (0, 0) = 0.5 makes −1 − 2 · 1 = −3; at the tolerance 0.35 the floor stays 0.35 and the
    /// last pivot, 0.4 + 1/3, is taken. Kills the mutant in which `largest` follows the active
    /// matrix (floor 1.05, two pivots), which the group's suite and the step reviews let pass.
    @Test func theFloorIsThatOfBAlsoAfterAnEntryHasGrownPastItsLargest() {
        var w = G4Workspace(m: 3)
        let dense: [[Double]] = [[0.5, 1, 0], [1, -1, 1], [0, 1, 0.4]]
        for i in 0..<3 {
            for p in 0..<3 where dense[i][p] != 0 {
                w.rows[i].append(G4Workspace.Entry(position: Int32(p), value: dense[i][p]))
                w.positionRows[p].append(Int32(i))
                w.rowCount[i] += 1
                w.colCount[p] += 1
                w.largest = max(w.largest, dense[i][p].magnitude)
            }
        }
        let count = w.factorize(pivotThreshold: 0.1, dropTolerance: 1e-14, singularityTolerance: 0.35)
        #expect(count == 3)
        #expect(w.pivots.map(\.row) == [0, 1, 2] && w.pivots.map(\.position) == [0, 1, 2])
        #expect(w.pivots.map(\.value)[1] == -3, "the entry that grew")
        #expect(w.largest == 1, "the largest entry of B, not of what the steps made")
    }

    /// Point 4, at an order the dense checks do not reach: LP-like bases of order 4,000 (a
    /// nucleus of 100 or 300, long rows of each kind) are factored completely, with the
    /// records LU-05 will read and B back from them to 1e-12 of its largest entry.
    @Test func basesOfOrderFourThousandAreFactoredCompletely() {
        var shapes: [G4Shape] = []
        shapes.append(G4Shape(m: 4000, nucleus: 0, long: .late, longRows: 3, seed: 4000))
        shapes.append(G4Shape(m: 4000, nucleus: 100, long: .nucleus, longRows: 3, seed: 4001))
        shapes.append(G4Shape(m: 4000, nucleus: 300, long: .early, longRows: 3, seed: 4002))
        shapes.append(G4Shape(m: 4000, nucleus: 100, nucleusExtra: 8, dominant: false, values: .coefficients, seed: 4003))
        for shape in shapes {
            let matrix = g4LPLike(shape)
            let start = g4ThreadSeconds()
            let w = g4Factorized(matrix)
            let seconds = g4ThreadSeconds() - start
            let facts = g4Facts(w, matrix)
            #expect(facts.count == matrix.m && facts.problems == [], "\(shape.label): \(facts.count) pivots, \(facts.problems)")
            #expect(facts.miss <= 1e-12 * facts.largest, "\(shape.label): miss \(facts.miss)")
            #expect(facts.stepMultiplier <= 10 * (1 + 1e-15), "\(shape.label)")
            print("G4 order 4,000: \(shape.label): \(seconds) s in this build, fill \(w.fillRatio), miss \(facts.miss / facts.largest)")
        }
    }
}
