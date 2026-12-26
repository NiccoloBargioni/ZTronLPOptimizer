// Review of group LU-03 (the pivot search with a threshold of the sparse LU factorization),
// the whole group.
// `ReviewLU03FindingTests`: one test per finding, red while the finding stands.
// `ReviewLU03ConfirmationTests`: what the review checked and found sound that `SparseLUTests`
// does not pin, and the tests that kill the mutants the group's suite let pass.

import Foundation
import Testing
import ZTronLPCore
@testable import ZTronLPNumerics
import ZTronLPTestSupport

private typealias R3Workspace = SparseLU.Workspace

// MARK: - Helpers of this file

/// A matrix of the review: the matrix B as dense rows, the pattern of the entries B stores
/// (a stored zero is an entry, a NaN is an entry), and the workspace, as built or after
/// singleton pivots and simulated drops. `pattern` follows the drops; `dense` is B.
private struct R3Case {
    var label: String
    var dense: [[Double]]
    var pattern: [[Bool]]
    var workspace: R3Workspace
    /// The largest magnitude of B (not a NaN), fixed at the build as `largest` is.
    var largestOfB: Double
}

/// A workspace written from B's entries (`pattern`), in ascending position in a row and
/// ascending row in a position's list; counts and `largest` (the largest magnitude that is
/// not a NaN) as `init(basic:lp:)` fills them.
private func r3Built(_ dense: [[Double]], pattern: [[Bool]]? = nil) -> R3Case {
    let m = dense.count
    let stored = pattern ?? dense.map { row in row.map { $0 != 0 || $0.isNaN } }
    var w = R3Workspace(m: m)
    for i in 0..<m {
        for p in 0..<m where stored[i][p] {
            let v = dense[i][p]
            w.rows[i].append(R3Workspace.Entry(position: Int32(p), value: v))
            w.positionRows[p].append(Int32(i))
            w.rowCount[i] += 1
            w.colCount[p] += 1
            if v.magnitude > w.largest { w.largest = v.magnitude }
        }
    }
    return R3Case(label: "", dense: dense, pattern: stored, workspace: w, largestOfB: w.largest)
}

/// The text of a pivot.
private func r3Text(_ pivot: (row: Int32, position: Int32)?) -> String {
    guard let pivot else { return "nil" }
    return "(\(pivot.row), \(pivot.position))"
}

/// The rule of §5.2's phase 2 (with "Singularity"), written a second time from the dense
/// active matrix (`denseMatrix()`), the activity flags and the pattern of B, by sorting rather
/// than by a scan. A position counts the active rows that store an entry in it; its largest
/// is the largest magnitude that is not a NaN; it is usable when that largest is above 0 and
/// not below `tolerance · largest of B`. Of the usable positions the four with the fewest
/// entries (then the lower index) are looked at. An entry there is a candidate when it is not
/// a NaN, not 0, not below the floor, and at least `threshold` times its position's largest.
/// The candidate of smallest (rows' count − 1)·(position's count − 1) wins, then the larger
/// magnitude, the lower row, the lower position. Returns the pivot's text and the usable
/// positions.
private func r3Rule(_ c: R3Case, threshold: Double, tolerance: Double) -> (pivot: String, usable: [Int]) {
    let w = c.workspace
    let m = w.m
    let dense = w.denseMatrix()
    func on(_ i: Int, _ p: Int) -> Bool { c.pattern[i][p] && w.rowActive[i] && w.positionActive[p] }
    let floor = tolerance * c.largestOfB
    var rowCounts = [Int](repeating: 0, count: m)
    var colCounts = [Int](repeating: 0, count: m)
    var colMax = [Double](repeating: 0, count: m)
    for i in 0..<m {
        for p in 0..<m where on(i, p) {
            rowCounts[i] += 1
            colCounts[p] += 1
            let v = dense[i][p]
            if !v.isNaN { colMax[p] = Swift.max(colMax[p], v.magnitude) }
        }
    }
    let usable = (0..<m).filter { colMax[$0] > 0 && colMax[$0] >= floor }
    let four = usable.sorted { (colCounts[$0], $0) < (colCounts[$1], $1) }.prefix(4)
    var candidates: [(count: Int, magnitude: Double, row: Int, position: Int)] = []
    for p in four {
        for i in 0..<m where on(i, p) {
            let v = dense[i][p]
            if v.isNaN || v == 0 || v.magnitude < floor || v.magnitude < threshold * colMax[p] { continue }
            candidates.append(((rowCounts[i] - 1) * (colCounts[p] - 1), v.magnitude, i, p))
        }
    }
    candidates.sort { a, b in
        if a.count != b.count { return a.count < b.count }
        if a.magnitude != b.magnitude { return a.magnitude > b.magnitude }
        if a.row != b.row { return a.row < b.row }
        return a.position < b.position
    }
    guard let best = candidates.first else { return ("nil", usable) }
    return ("(\(best.row), \(best.position))", usable)
}

/// The active matrix the workspace holds equals B restricted to the active rows and positions
/// and to the entries not dropped (`pattern`): a list of what differs.
private func r3ActiveDifferences(_ c: R3Case) -> [String] {
    let w = c.workspace
    let dense = w.denseMatrix()
    var differences: [String] = []
    for i in 0..<w.m {
        for p in 0..<w.m {
            let on = c.pattern[i][p] && w.rowActive[i] && w.positionActive[p]
            let expected = on ? c.dense[i][p] : 0
            let held = dense[i][p]
            if !(held == expected || (held.isNaN && expected.isNaN)) { differences.append("(\(i), \(p))") }
        }
    }
    return differences
}

/// A copy with every row's entries and every position's list in another order.
private func r3Shuffled(_ w: R3Workspace, seed: UInt64) -> R3Workspace {
    var rng = SeededGenerator(seed: seed)
    var copy = w
    for i in 0..<copy.m { copy.rows[i].shuffle(using: &rng) }
    for p in 0..<copy.m { copy.positionRows[p].shuffle(using: &rng) }
    return copy
}

/// A random value: magnitude 10^u with u uniform in `exponents`, random sign.
private func r3Value(_ rng: inout SeededGenerator, _ exponents: ClosedRange<Double>) -> Double {
    let magnitude = pow(10, rng.uniform(in: exponents))
    return rng.chance(0.5) ? magnitude : -magnitude
}

/// Takes the singletons the way LU-04.5 will (seed, then run), at a tolerance.
private func r3AfterSingletons(_ c: R3Case, tolerance: Double = 1e-11) -> R3Case {
    var copy = c
    copy.workspace.seedSingletonQueues()
    _ = copy.workspace.runSingletons(singularityTolerance: tolerance)
    return copy
}

/// Drops the entry of active row `row` in active position `position` the way LU-04.4 will:
/// out of the row and both counts at once, the position's list keeps naming the row.
private func r3Drop(_ c: inout R3Case, row: Int, position: Int) {
    guard let slot = c.workspace.rows[row].firstIndex(where: { Int($0.position) == position }) else { return }
    c.workspace.rows[row].remove(at: slot)
    c.workspace.rowCount[row] -= 1
    c.workspace.colCount[position] -= 1
    c.pattern[row][position] = false
}

/// The mixedBasis family the group's tests use (same sizes, densities, shares and seeds).
private func r3FamilyNuclei() -> [R3Case] {
    let sizes: [(Int, Double)] = [
        (4, 0.5), (12, 0.05), (12, 0.9), (40, 0.1), (40, 0.6), (90, 0.03), (90, 0.3), (160, 0.02), (160, 0.15),
    ]
    var cases: [R3Case] = []
    for (m, density) in sizes {
        for trial in 0..<4 {
            let seed = UInt64(m * 1000 + trial)
            let lp = matrixLP(rows: m, density: density, seed: seed)
            let basic = mixedBasis(lp, structural: [1.0, 0.7, 0.4, 0.1][trial], seed: seed &+ 7)
            let b = basisMatrix(basic, lp)
            let dense = (0..<m).map { i in (0..<m).map { b[i, $0] } }
            var c = R3Case(
                label: "family m=\(m) density=\(density) trial=\(trial)", dense: dense,
                pattern: dense.map { row in row.map { $0 != 0 } }, workspace: R3Workspace(basic: basic, lp: lp),
                largestOfB: dense.joined().reduce(0) { Swift.max($0, $1.magnitude) })
            c = r3AfterSingletons(c)
            if c.workspace.rowActive.contains(true) { cases.append(c) }
        }
    }
    return cases
}

/// The matrices of the review (seeded): random sparse ones with entries of mixed size,
/// integer ones (ties of magnitude and count), positions of tiny entries, stored zeros and
/// NaNs, a column named twice, dense blocks (all equal: every key ties but the row), 1 × 1
/// and empty ones, triangles bordered by a dense block (a nucleus after the singletons);
/// about half after `runSingletons()`, some with an entry dropped as LU-04.4 will.
private func r3Matrices() -> [R3Case] {
    var all: [R3Case] = []
    func add(_ label: String, _ c: R3Case) {
        var c = c
        c.label = label
        all.append(c)
    }
    for seed in 0..<90 {
        var rng = SeededGenerator(seed: UInt64(5000 + seed))
        let m = rng.integer(in: 1...24)
        let density = rng.uniform(in: 0.08...0.7)
        let kind = seed % 6
        var dense = [[Double]](repeating: [Double](repeating: 0, count: m), count: m)
        var stored = [[Bool]](repeating: [Bool](repeating: false, count: m), count: m)
        for i in 0..<m {
            for p in 0..<m where i == p || rng.chance(density) {
                stored[i][p] = true
                switch kind {
                case 1, 4: dense[i][p] = Double(rng.integer(in: 1...3)) * (rng.chance(0.5) ? 1 : -1)
                default: dense[i][p] = r3Value(&rng, -3...3)
                }
            }
        }
        if kind == 2 {
            // Positions of tiny entries: below 1e-11 times the largest of B, or about it.
            for p in 0..<m where rng.chance(0.4) {
                for i in 0..<m where stored[i][p] { dense[i][p] = r3Value(&rng, -16 ... -8) }
            }
        }
        if kind == 3 {
            // Stored zeros and NaNs.
            for i in 0..<m {
                for p in 0..<m where stored[i][p] && rng.chance(0.15) { dense[i][p] = rng.chance(0.5) ? 0 : .nan }
            }
        }
        if kind == 5 && m >= 2 {
            // A column named twice: position b is a copy of position a.
            let a = rng.integer(in: 0...(m - 1))
            var b = rng.integer(in: 0...(m - 1))
            if b == a { b = (a + 1) % m }
            for i in 0..<m {
                dense[i][b] = dense[i][a]
                stored[i][b] = stored[i][a]
            }
        }
        var c = r3Built(dense, pattern: stored)
        if seed % 2 == 1 { c = r3AfterSingletons(c) }
        if seed % 4 == 3 {
            // One drop in an active position, in a row that keeps another entry.
            var done = false
            for i in 0..<m where !done && c.workspace.rowActive[i] && c.workspace.rowCount[i] >= 2 {
                let p = Int(c.workspace.rows[i][0].position)
                r3Drop(&c, row: i, position: p)
                done = true
            }
        }
        add("random seed \(seed) kind \(kind) m=\(m)", c)
    }
    // Dense blocks: all ones (only the row and the position tell candidates apart) and integers.
    for k in 1...7 {
        add("ones \(k)", r3Built([[Double]](repeating: [Double](repeating: 1, count: k), count: k)))
        add("integers \(k)", r3Built((0..<k).map { i in (0..<k).map { p in Double((i * 7 + p * 3) % 5 + 1) * ((i + p) % 2 == 0 ? 1 : -1) } }))
    }
    // 1 × 1, nothing, nothing active.
    add("1x1 -7", r3Built([[-7]]))
    add("1x1 tiny", r3Built([[1e-300]]))
    add("1x1 stored zero", r3Built([[0]], pattern: [[true]]))
    add("1x1 NaN", r3Built([[.nan]]))
    add("m=0", r3Built([]))
    add("3x3 empty", r3Built([[0, 0, 0], [0, 0, 0], [0, 0, 0]]))
    // Triangles bordered by a dense block, rows and positions shuffled; after the singletons.
    for seed in 0..<8 {
        var rng = SeededGenerator(seed: UInt64(7000 + seed))
        let m = rng.integer(in: 6...30)
        let block = rng.integer(in: 2...5)
        var dense = [[Double]](repeating: [Double](repeating: 0, count: m), count: m)
        for i in 0..<m {
            for p in 0...i where p == i || rng.chance(0.3) { dense[i][p] = r3Value(&rng, -2...2) }
        }
        for i in (m - block)..<m { for p in 0..<m where rng.chance(0.8) { dense[i][p] = r3Value(&rng, -2...2) } }
        for p in (m - block)..<m { for i in 0..<m where rng.chance(0.8) { dense[i][p] = r3Value(&rng, -2...2) } }
        let rowOrder = (0..<m).shuffled(using: &rng)
        let positionOrder = (0..<m).shuffled(using: &rng)
        let permuted = rowOrder.map { i in positionOrder.map { dense[i][$0] } }
        add("bordered triangle \(seed) m=\(m) block=\(block)", r3AfterSingletons(r3Built(permuted)))
    }
    all += r3FamilyNuclei()
    return all
}

/// The best of three times of `body`, in seconds.
private func r3BestOfThree(_ body: () -> Void) -> Double {
    var best = Double.infinity
    for _ in 0..<3 {
        let start = DispatchTime.now().uptimeNanoseconds
        body()
        best = Swift.min(best, Double(DispatchTime.now().uptimeNanoseconds - start) / 1e9)
    }
    return best
}

/// A singleton-free lower Hessenberg matrix of order n: row i holds positions 0 … i + 1.
/// Position p holds rows p − 1 … n − 1, so the counts fall along the index (n, n, n − 1, …, 2)
/// and every position enters the list of the four sparsest when the scan reaches it.
private func r3Hessenberg(_ n: Int) -> R3Workspace {
    var dense = [[Double]](repeating: [Double](repeating: 0, count: n), count: n)
    for i in 0..<n {
        for p in 0...Swift.min(i + 1, n - 1) { dense[i][p] = 1 + Double((i * 31 + p * 17) % 13) / 4 }
    }
    return r3Built(dense).workspace
}

/// An order-m basis whose singletons take m − 6 pivots: a diagonal of 2 beside a 6 × 6 dense
/// block in the last rows and positions. What is left is the block: 6 active positions of m.
private func r3SmallNucleus(_ m: Int) -> R3Workspace {
    var w = R3Workspace(m: m)
    func put(_ i: Int, _ p: Int, _ v: Double) {
        w.rows[i].append(R3Workspace.Entry(position: Int32(p), value: v))
        w.positionRows[p].append(Int32(i))
        w.rowCount[i] += 1
        w.colCount[p] += 1
        w.largest = Swift.max(w.largest, v.magnitude)
    }
    for i in 0..<(m - 6) { put(i, i, 2) }
    for i in (m - 6)..<m { for p in (m - 6)..<m { put(i, p, 1 + Double((i * 5 + p * 3) % 7)) } }
    w.seedSingletonQueues()
    let taken = w.runSingletons()
    precondition(taken == m - 6)
    return w
}

/// The root of the package: the file is `Tests/ZTronLPNumericsTests/ReviewLU03Tests.swift`.
private func r3Root() -> URL {
    URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
}

// MARK: - Findings

@Suite struct ReviewLU03FindingTests {
    /// Finding 1 (medium, cost): §5.2 says "The pivot search scans the active positions for
    /// the four sparsest: O(active) per pivot, O(nucleus²) in all". `sparsestPositions` walks
    /// `0..<m` and tests `positionActive[p]` for each: O(m) per pivot, O(m · nucleus) in all,
    /// however few positions the singletons leave. Here the nucleus is the same 6 × 6 block
    /// and m grows by 64 (1,000 to 64,000; 6 active positions in both): the time of a search
    /// grows by about the same factor (× 70 in debug, best of three, 0.05 s to 3.6 s for 200
    /// searches at a load of 30; × 105 and × 95 with the 50 searches of this test). Red while
    /// the time grows by more than 8 (an O(active) search does not grow).
    @Test func theScanWalksEveryPositionNotTheActiveOnes() {
        func time(_ m: Int) -> Double {
            let w = r3SmallNucleus(m)
            #expect(w.positionActive.filter { $0 }.count == 6)
            return r3BestOfThree {
                for _ in 0..<50 {
                    let chosen = w.choosePivot(singularityTolerance: 1e-11)
                    precondition(chosen != nil)
                }
            }
        }
        let small = time(1000)
        let large = time(64000)
        let ratio = large / small
        #expect(ratio <= 8, "6 active positions in both, m × 64, time × \(ratio) (\(small) s to \(large) s): the search is O(m), not O(active)")
    }

    /// Finding 2 (medium, cost; the author's F1, measured): with the floor, `sparsestPositions`
    /// asks `columnMax` of every position that would enter the list by its count, and
    /// `columnMax` finds each value with `entry(row:position:)`, a walk along the row. When
    /// the counts fall along the index every active position enters, and one search costs
    /// Σ over positions of Σ over its rows of the place of the position in the row: about n³/6
    /// entries for a lower Hessenberg nucleus of order n with n²/2 nonzeros (counted with a
    /// scratch counter, since removed: n = 100, 400 give 179,497 and 10,838,147 entries read
    /// for 5,149 and 80,599 nonzeros, × 60 for × 15.7; 104 and 404 calls of `columnMax`).
    /// Red while the time grows by more than 32 (twice the growth of the nonzeros) from
    /// n = 100 to n = 400 (measured × 60 in debug, 0.018 s to 1.1 s).
    @Test func theSearchCostsTheCubeOfTheOrderWhenTheCountsFallAlongTheIndex() {
        func time(_ n: Int) -> Double {
            let w = r3Hessenberg(n)
            return r3BestOfThree {
                let chosen = w.choosePivot(singularityTolerance: 1e-11)
                precondition(chosen != nil)
            }
        }
        _ = time(50)
        let small = time(100)
        let large = time(400)
        let ratio = large / small
        #expect(ratio <= 32, "nonzeros × 15.7, time × \(ratio) (\(small) s to \(large) s): one search is not O(active)")
    }

    /// Finding 3 (medium, wording; the author's F3, confirmed): the doc comment of
    /// `choosePivot` (`SparseLU.swift`, line 381) says "A usable position always has a
    /// candidate: its largest entry", and so "`nil` says that no usable position is left".
    /// That holds only for a threshold of at most 1 (E6); `pivotThreshold` is a parameter with
    /// no check: at 2 (or 1.5, or NaN) the identity of order 2 gives `nil` with both positions
    /// usable (`threshold above one returns nil` below, green, shows it). Red while the
    /// sentence stands as written.
    @Test func theCommentSaysAUsablePositionAlwaysHasACandidate() throws {
        let source = try String(
            contentsOf: r3Root().appendingPathComponent("Sources/ZTronLPNumerics/SparseLU.swift"), encoding: .utf8)
        let identity = r3Built([[1, 0], [0, 1]]).workspace
        #expect(identity.sparsestPositions(floor: 1e-11) == [0, 1])
        #expect(r3Text(identity.choosePivot(pivotThreshold: 2, singularityTolerance: 1e-11)) == "nil")
        #expect(
            !source.contains("A usable position always has\n    /// a candidate: its largest entry."),
            "the sentence holds only for pivotThreshold <= 1")
    }
}

// MARK: - Confirmations

@Suite struct ReviewLU03ConfirmationTests {
    /// Judge-first 1, 2 and open choices 1, 2, 9: on every matrix of `r3Matrices()` (144:
    /// random ones with entries of mixed size, ties, tiny positions, stored zeros, NaNs, a
    /// column named twice, dense blocks, 1 × 1, empty, bordered triangles, the nuclei of the
    /// family; half after the singletons, some with a drop), for five thresholds and four
    /// tolerances, `choosePivot` equals the rule written again (`r3Rule`) on the workspace and
    /// on 20 shuffles of it; `nil` comes exactly when no position is usable; the chosen entry
    /// passes the threshold over the active rows and every multiplier LU-04 will form from it
    /// is at most 1 / threshold.
    @Test func theChoiceIsTheRuleOnMatricesOfMyOwn() {
        let cases = r3Matrices()
        var differences: [String] = []
        var chosen = 0
        var refused = 0
        var multipliers = 0
        var worst = 0.0
        for c in cases {
            let active = r3ActiveDifferences(c)
            if !active.isEmpty { differences.append("\(c.label): the active matrix differs at \(active.prefix(3))") }
            let copies = (0..<20).map { r3Shuffled(c.workspace, seed: UInt64(900 + $0)) }
            for tolerance in [0, 1e-11, 1e-3, 0.5] {
                for threshold in [0, 0.01, 0.1, 0.5, 1] {
                    let rule = r3Rule(c, threshold: threshold, tolerance: tolerance)
                    let pivot = c.workspace.choosePivot(pivotThreshold: threshold, singularityTolerance: tolerance)
                    let text = r3Text(pivot)
                    if text != rule.pivot {
                        differences.append("\(c.label) u=\(threshold) tol=\(tolerance): \(text) for \(rule.pivot)")
                    }
                    for (s, copy) in copies.enumerated() {
                        let again = r3Text(copy.choosePivot(pivotThreshold: threshold, singularityTolerance: tolerance))
                        if again != text { differences.append("\(c.label) u=\(threshold) tol=\(tolerance) shuffle \(s): \(again) for \(text)") }
                    }
                    if (pivot == nil) != rule.usable.isEmpty {
                        differences.append("\(c.label) u=\(threshold) tol=\(tolerance): nil is \(pivot == nil), usable \(rule.usable)")
                    }
                    guard let pivot else { refused += 1; continue }
                    chosen += 1
                    // Stability (E6): over the active rows of the position, by the dense matrix.
                    let dense = c.workspace.denseMatrix()
                    let i = Int(pivot.row)
                    let p = Int(pivot.position)
                    let value = dense[i][p]
                    for k in 0..<c.workspace.m where k != i && c.workspace.rowActive[k] && c.pattern[k][p] {
                        let other = dense[k][p]
                        if other.isNaN { continue }
                        if threshold > 0 && value.magnitude < threshold * other.magnitude {
                            differences.append("\(c.label) u=\(threshold): |\(value)| below u times |\(other)|")
                        }
                        let multiplier = (other / value).magnitude
                        multipliers += 1
                        if threshold > 0 {
                            worst = Swift.max(worst, multiplier * threshold)
                            if multiplier > (1 / threshold) * (1 + 1e-15) {
                                differences.append("\(c.label) u=\(threshold): multiplier \(multiplier)")
                            }
                        }
                    }
                }
            }
        }
        #expect(differences.isEmpty, "\(differences.count) differences, first: \(differences.prefix(5))")
        #expect(cases.count > 130)
        #expect(chosen > 2000 && refused > 150, "chosen \(chosen), refused \(refused)")
        #expect(multipliers > 5000, "multipliers formed: \(multipliers)")
        #expect(worst <= 1 + 1e-15 && worst > 0.99, "the largest multiplier times the threshold: \(worst)")
    }

    /// Judge-first 2: after a position singleton the pivoted row stays named in the lists of
    /// the positions it held an entry in, with its value (in U) the largest of that list;
    /// `columnMax` does not see it, and the threshold is measured against the rows still active.
    /// The same for an entry dropped from an active row (LU-04.4's kind of stale entry).
    @Test func aStaleEntryThatWasTheLargestIsNotSeen() {
        var c = r3Built([[1, 100, 0], [0, 2, 3], [0, 4, 5]])
        c.workspace.seedSingletonQueues()
        #expect(c.workspace.runSingletons() == 1)
        #expect(c.workspace.positionRows[1] == [0, 1, 2], "the list still names the pivoted row")
        #expect(c.workspace.uRows[0].contains { $0.position == 1 && $0.value == 100 })
        #expect(c.workspace.columnMax(1) == 4)
        // With the 100 counted, a threshold of 0.1 would refuse the 4 (bar 10); without, the 4 passes.
        #expect(r3Text(c.workspace.choosePivot(pivotThreshold: 0.5, singularityTolerance: 1e-11)) == "(2, 2)")
        #expect(r3Text(c.workspace.choosePivot(pivotThreshold: 1, singularityTolerance: 1e-11)) == "(2, 2)")
        // An entry of 1000 dropped from active row 0 in position 0: gone from the maximum. With
        // the 1000 counted the 3 of (1, 0) (count 0) would be below the bar and (0, 1) would win.
        var d = r3Built([[1000, 1], [3, 1]])
        #expect(d.workspace.columnMax(0) == 1000)
        r3Drop(&d, row: 0, position: 0)
        #expect(d.workspace.positionRows[0] == [0, 1])
        #expect(d.workspace.columnMax(0) == 3)
        #expect(r3Text(d.workspace.choosePivot(singularityTolerance: 1e-11)) == r3Rule(d, threshold: 0.1, tolerance: 1e-11).pivot)
        #expect(r3Text(d.workspace.choosePivot(singularityTolerance: 1e-11)) == "(1, 0)")
    }

    /// Row LU-03.3, "over the four positions": the fourth sparsest position is looked at.
    /// With the limit 3 instead of 4 the choice changes (kills that mutant): the fourth
    /// position holds the only candidate of count 3, the others count 8 or 12.
    @Test func theFourthSparsestPositionIsLookedAt() {
        // Rows 0 to 2 fill positions 0 to 3; row 5 holds a 9 in position 3 and a 1 in position 4.
        var dense = [[Double]](repeating: [Double](repeating: 0, count: 6), count: 6)
        for p in 0..<4 { for i in 0..<3 { dense[i][p] = Double(1 + (i + p) % 3) } }
        dense[5][3] = 9
        dense[3][4] = 1; dense[4][4] = 1; dense[5][4] = 1; dense[0][4] = 1
        dense[3][5] = 2; dense[4][5] = 3; dense[1][5] = 1; dense[2][5] = 1
        let c = r3Built(dense)
        // Counts: positions 0..2 hold 3, position 3 holds 4; the four sparsest: 0, 1, 2, 3.
        #expect(c.workspace.colCount == [3, 3, 3, 4, 4, 4])
        #expect(c.workspace.sparsestPositions(floor: 0) == [0, 1, 2, 3])
        #expect(c.workspace.sparsestPositions(limit: 3, floor: 0) == [0, 1, 2])
        // Row 5 has two entries (positions 3 and 4): count (2 − 1)·(4 − 1) = 3 beats the 4s of positions 0..2.
        #expect(r3Text(c.workspace.choosePivot(singularityTolerance: 1e-11)) == r3Rule(c, threshold: 0.1, tolerance: 1e-11).pivot)
        #expect(r3Text(c.workspace.choosePivot(singularityTolerance: 1e-11)) == "(5, 3)")
    }

    /// Open choice 2 and the floor of the scan: a usable position whose largest entry is the
    /// only one above the floor still gives a candidate (the largest), at every threshold of at
    /// most 1; the floor is relative to the largest entry of B (a floor of the tolerance alone
    /// chooses differently).
    @Test func theFloorIsTheToleranceTimesTheLargestOfB() {
        // Largest of B is 1000; at the tolerance 1e-3 the floor is 1: position 0 (its one entry
        // 0.5, Markowitz count 0) is not usable, position 1 (largest 2, beside a 0.9 below the
        // floor) is. A floor of the tolerance alone (1e-3) would choose the 0.5.
        let c = r3Built([[0.5, 2, 0], [0, 0.9, 1000], [0, 0, 7]])
        #expect(c.workspace.largest == 1000)
        #expect(c.workspace.sparsestPositions(floor: 1) == [1, 2])
        for threshold in [0, 0.1, 0.45, 1] {
            #expect(r3Text(c.workspace.choosePivot(pivotThreshold: threshold, singularityTolerance: 1e-3)) == r3Rule(c, threshold: threshold, tolerance: 1e-3).pivot)
        }
        // Count 1 for the 2 of (0, 1) and the 1000 of (1, 2): the larger magnitude.
        #expect(r3Text(c.workspace.choosePivot(pivotThreshold: 0.1, singularityTolerance: 1e-3)) == "(1, 2)")
        // At the tolerance 1e-4 (floor 0.1) position 0 is usable and its 0.5 (count 0) wins.
        #expect(r3Text(c.workspace.choosePivot(pivotThreshold: 0.1, singularityTolerance: 1e-4)) == "(0, 0)")
    }

    /// Open choice 9: a NaN is never chosen and never hides a usable entry; a position of NaNs
    /// alone is not usable; a NaN in the threshold's place refuses everything.
    @Test func aNaNIsNeverChosenAndHidesNothing() {
        let c = r3Built([[.nan, 1e-3, 0], [5, .nan, 0], [0, 2, 3]])
        #expect(c.workspace.columnMax(0) == 5)
        #expect(c.workspace.columnMax(1) == 2)
        for threshold in [0, 0.1, 1] {
            let rule = r3Rule(c, threshold: threshold, tolerance: 0)
            #expect(r3Text(c.workspace.choosePivot(pivotThreshold: threshold, singularityTolerance: 0)) == rule.pivot)
        }
        let nans = r3Built([[.nan, 0], [0, .nan]])
        #expect(nans.workspace.sparsestPositions(floor: 0) == [])
        #expect(r3Text(nans.workspace.choosePivot(pivotThreshold: 0, singularityTolerance: 0)) == "nil")
        #expect(r3Text(c.workspace.choosePivot(pivotThreshold: .nan, singularityTolerance: 0)) == "nil")
    }

    /// Open choice 6 and mutant "higher position": two candidates of one row with equal count
    /// and magnitude in two positions of equal count: the lower position, in either walk.
    @Test func theLastTieGoesToTheLowerPosition() {
        // Row 0 holds 4 in positions 1 and 2, both of count 2; every other candidate counts more.
        let c = r3Built([[0, 4, 4], [1, 1, 0], [1, 0, 1]])
        #expect(r3Text(c.workspace.choosePivot(pivotThreshold: 0.5, singularityTolerance: 1e-11)) == "(0, 1)")
        #expect(r3Text(c.workspace.choosePivot(pivotThreshold: 0.5, singularityTolerance: 1e-11)) == r3Rule(c, threshold: 0.5, tolerance: 1e-11).pivot)
    }

    /// The threshold above one: no entry may pass, and `nil` comes back with usable positions
    /// left (what finding 3 is about; the behaviour is the parameter's, pinned here as it is).
    @Test func aThresholdAboveOneReturnsNil() {
        let identity = r3Built([[1, 0], [0, 1]]).workspace
        #expect(r3Text(identity.choosePivot(pivotThreshold: 1, singularityTolerance: 1e-11)) == "(0, 0)")
        #expect(r3Text(identity.choosePivot(pivotThreshold: 1.5, singularityTolerance: 1e-11)) == "nil")
    }

    /// Row LU-03.1, "in one scan": a scan of a bigger family against the sort (every limit 1
    /// to 7, with and without a floor), on the matrices of the review.
    @Test func theScanEqualsASortOnTheReviewMatrices() {
        var differences: [String] = []
        for c in r3Matrices() {
            let w = c.workspace
            for floor in [nil, 0, 1e-9 * w.largest, 0.3 * w.largest] as [Double?] {
                let eligible = (0..<w.m).filter { p in
                    guard w.positionActive[p], w.colCount[p] > 0 else { return false }
                    guard let floor else { return true }
                    let largest = w.columnMax(Int32(p))
                    return largest > 0 && largest >= floor
                }
                let sorted = eligible.sorted { (w.colCount[$0], $0) < (w.colCount[$1], $1) }.map { Int32($0) }
                for limit in 1...7 where w.sparsestPositions(limit: limit, floor: floor) != Array(sorted.prefix(limit)) {
                    differences.append("\(c.label) limit \(limit) floor \(String(describing: floor))")
                }
            }
        }
        #expect(differences.isEmpty, "\(differences.prefix(5))")
    }
}
