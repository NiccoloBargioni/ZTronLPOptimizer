// Review of step LU-05.2 (`SparseLU.solveL`, the L part of `ftran`), this step alone.
// `ReviewLU05Step2FindingTests`: one test per finding, red while the finding stands.
// `ReviewLU05Step2ConfirmationTests`: what the review checked and found sound that
// `SparseLUTests` does not pin, and the tests that kill the mutants its tests let pass.

import Foundation
import Testing
import ZTronLPCore
@testable import ZTronLPNumerics
import ZTronLPTestSupport

private typealias R52Workspace = SparseLU.Workspace

// MARK: - Helpers of this file

/// A problem whose structural columns are `columns` (row, value), with its basis.
private func r52Problem(rows m: Int, columns: [[(Int, Double)]], basic: [Int32]) -> (lp: CompiledLP, basic: [Int32]) {
    let n = columns.count
    var entries: [(row: Int, col: Int, value: Double)] = []
    for (j, column) in columns.enumerated() { for (i, v) in column { entries.append((i, j, v)) } }
    let lp = CompiledLP(
        a: SparseCSC.fromTriplets(rows: m, cols: n, entries), c: [Double](repeating: 0, count: n),
        xl: [Double](repeating: 0, count: n), xu: [Double](repeating: .infinity, count: n),
        rl: [Double](repeating: 0, count: m), ru: [Double](repeating: 1, count: m))
    return (lp, basic)
}

/// The columns of a dense matrix given by rows, without its zeros.
private func r52Columns(_ dense: [[Double]]) -> [[(Int, Double)]] {
    dense.indices.map { j in dense.indices.compactMap { i in dense[i][j] == 0 ? nil : (i, dense[i][j]) } }
}

/// An LP-like basis whose rows and positions are shuffled apart, so that a row and a position
/// of one index have nothing to do with each other. In a hidden order: `a` columns, half of
/// them logicals, with entries in their own row and in rows of `a` before it (position
/// singletons); a nucleus of `d` columns with entries in it and in the rows of `a`; and `c`
/// columns with an entry in their own row, in later rows of `c`, in the nucleus and in `a`
/// (row singletons, whose multipliers no threshold bounds). Magnitudes from 1e-3 to 1e3.
private func r52LPLike(_ a: Int, _ d: Int, _ c: Int, seed: UInt64) -> (lp: CompiledLP, basic: [Int32]) {
    var rng = SeededGenerator(seed: seed)
    let m = a + d + c
    let rowOf = Array(0..<m).shuffled(using: &rng)
    let positionOf = Array(0..<m).shuffled(using: &rng)
    func value(_ rng: inout SeededGenerator) -> Double {
        let magnitude = Foundation.pow(10, rng.uniform(in: -3...3))
        return rng.chance(0.5) ? magnitude : -magnitude
    }
    var columns: [[(Int, Double)]] = []
    var basic = [Int32](repeating: 0, count: m)
    for s in 0..<m {
        if s < a && rng.chance(0.5) {
            basic[positionOf[s]] = Int32(m + rowOf[s])  // a logical (the problem has m columns)
            columns.append([(rowOf[s], 1)])
            continue
        }
        var hidden = Set([s])
        if s < a {
            for _ in 0..<2 where s > 0 { hidden.insert(rng.integer(in: 0...(s - 1))) }
        } else if s < a + d {
            for i in a..<(a + d) where rng.chance(0.4) { hidden.insert(i) }
            if a > 0 { hidden.insert(rng.integer(in: 0...(a - 1))) }
        } else {
            for _ in 0..<2 where s < m - 1 { hidden.insert(rng.integer(in: (s + 1)...(m - 1))) }
            for _ in 0..<2 where a + d > 0 { hidden.insert(rng.integer(in: 0...(a + d - 1))) }
        }
        basic[positionOf[s]] = Int32(s)
        columns.append(hidden.sorted().map { (rowOf[$0], value(&rng)) })
    }
    return r52Problem(rows: m, columns: columns, basic: basic)
}

/// One matrix of the review's family, factored.
private struct R52Case {
    var label: String
    var m: Int
    var lu: SparseLU
}

/// 110 seeded matrices, factored at the defaults: 40 of LU-04's kind (`matrixLP` and
/// `mixedBasis`, their positions shuffled), 40 LP-like, and 30 of small whole numbers, where
/// updates cancel, a list names a row twice, and some are singular (their factors stop
/// short of m and are kept as they stand).
private func r52Family() -> [R52Case] {
    var family: [R52Case] = []
    func add(_ label: String, _ problem: (lp: CompiledLP, basic: [Int32])) {
        var w = R52Workspace(basic: problem.basic, lp: problem.lp)
        _ = w.factorize(pivotThreshold: 0.1, dropTolerance: 1e-14, singularityTolerance: 1e-11)
        family.append(R52Case(label: label, m: problem.lp.m, lu: SparseLU(factors: w)))
    }
    for k in 0..<40 {
        let seed = UInt64(520_000 + k)
        var rng = SeededGenerator(seed: seed)
        let m = 4 + 2 * k
        let lp = matrixLP(rows: m, density: k % 2 == 0 ? 0.05 : 0.4, seed: seed)
        let basic = mixedBasis(lp, structural: [1.0, 0.7, 0.4][k % 3], seed: seed &+ 7).shuffled(using: &rng)
        add("LU-04's kind, seed \(seed), m = \(m)", (lp, basic))
    }
    for k in 0..<40 {
        let seed = UInt64(521_000 + k)
        add("LP-like, seed \(seed)", r52LPLike(5 + k, 3 + k / 2, 4 + k / 2, seed: seed))
    }
    for k in 0..<30 {
        var rng = SeededGenerator(seed: UInt64(522_000 + k))
        let m = 5 + k / 3
        let dense = (0..<m).map { _ in (0..<m).map { _ in rng.chance(0.5) ? Double(rng.integer(in: -2...2)) : 0 } }
        add("whole numbers, seed \(522_000 + k), m = \(m)", r52Problem(rows: m, columns: r52Columns(dense), basic: (0..<m).map { Int32($0) }))
    }
    return family
}

/// L with rows AND columns indexed by row of B: 1 on the diagonal, and in (k, i_t) the
/// multiplier that eta t holds for row k. No pivot order goes into it, and a position never
/// does. Returned with what is wrong with the etas: an entry in its own pivot's row, in a
/// row pivoted before it, or in a row the eta has already named.
private func r52DenseL(_ lu: SparseLU) -> (l: [[Double]], faults: [String]) {
    let m = lu.m
    var l = [[Double]](repeating: [Double](repeating: 0, count: m), count: m)
    for i in 0..<m { l[i][i] = 1 }
    var faults: [String] = []
    var pivoted = [Bool](repeating: false, count: m)
    for (t, eta) in lu.etas.enumerated() {
        let i = Int(eta.pivotRow)
        if eta.pivotRow != lu.pivots[t].row { faults.append("eta \(t) is not of its pivot's row") }
        pivoted[i] = true
        var named = Set<Int32>()
        for (s, k) in eta.rows.enumerated() {
            if pivoted[Int(k)] { faults.append("eta \(t) names row \(k), pivoted already") }
            if !named.insert(k).inserted { faults.append("eta \(t) names row \(k) twice") }
            l[Int(k)][i] = eta.multipliers[s]
        }
    }
    return (l, faults)
}

/// The forward substitution written from the rows of the dense L: `y[i]` is b[i] minus
/// `L[i][i_s] · y[i_s]` for each pivot s before i's, one product and one subtraction at a
/// time in pivot order; a zero of L is no entry.
private func r52ForwardSubstitution(_ lu: SparseLU, _ l: [[Double]], _ b: [Double]) -> [Double] {
    var y = b
    var order = lu.pivots.map { Int($0.row) }
    let taken = order.count
    var isPivoted = [Bool](repeating: false, count: lu.m)
    for i in order { isPivoted[i] = true }
    order += (0..<lu.m).filter { !isPivoted[$0] }
    for (s, i) in order.enumerated() {
        for r in order[0..<min(s, taken)] where l[i][r] != 0 { y[i] = y[i] - l[i][r] * y[r] }
    }
    return y
}

/// The factors of a singular 3 × 3 whose rows are multiples of one another: one pivot, two
/// rows left without one, and an eta that names both.
private func r52ShortFactors() -> SparseLU {
    let dense: [[Double]] = [[1, 1, 1], [2, 2, 2], [-3, -3, -3]]
    let problem = r52Problem(rows: 3, columns: r52Columns(dense), basic: [0, 1, 2])
    var w = R52Workspace(basic: problem.basic, lp: problem.lp)
    _ = w.factorize(pivotThreshold: 0.1, dropTolerance: 1e-14, singularityTolerance: 1e-11)
    return SparseLU(factors: w)
}

private func r52Text(_ path: String) throws -> String {
    let root = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    return try String(contentsOf: root.appendingPathComponent(path), encoding: .utf8)
}

// MARK: - Findings

@Suite struct ReviewLU05Step2FindingTests {
    /// Finding 1 (medium by the scale, a row not met as worded; nothing can happen to a user):
    /// row LU-05.2 says "as a private function" and `solveL` is internal, because the test the
    /// same row names has to call it. The type is internal, so nothing outside the module sees
    /// it. Red while the row says private and the code does not; either repair turns it green.
    @Test func rowLU052SaysPrivateWhereTheFunctionIsInternal() throws {
        let row = try #require(
            r52Text("SPECIFICATION-v0.2.md").split(separator: "\n").first { $0.hasPrefix("| LU-05.2 |") })
        let source = try r52Text("Sources/ZTronLPNumerics/SparseLU.swift")
        #expect(
            !row.contains("private function") || source.contains("private func solveL("),
            "the row says private, the code declares `func solveL`")
    }

    /// Finding 2 (low, wording of the design): §5.3 says that both solves "skip a pivot whose
    /// value is zero". `solveL` skips nothing. For the L part the only value a step can be
    /// skipped for is `y[i_t]`, and that is what the same words mean in §5.8 (the sparse
    /// kernel "walks the pivot order, skips zero pivots"; row LU-17.4: "skips eta t when
    /// `y[i_t] == 0`") and what `EtaFile.applyForward` does. The built reading is sound and
    /// is §5.8's dense kernel; it is the sentence that should say which kernel skips. Red
    /// while the sentence stands and an eta is applied to a zero (seen in the sign of row 1).
    @Test func section53SaysAZeroValueIsSkippedWhereTheLPartSkipsNothing() throws {
        let spec = try r52Text("SPECIFICATION-v0.2.md").split(whereSeparator: \.isWhitespace).joined(separator: " ")
        var w = R52Workspace(m: 2)
        w.pivots = [.init(row: 0, position: 1, value: 1), .init(row: 1, position: 0, value: 1)]
        w.lEtas = [.init(pivotRow: 0, rows: [1], multipliers: [-1]), .init(pivotRow: 1, rows: [], multipliers: [])]
        var y = [0, -0.0]
        SparseLU(factors: w).solveL(&y)
        let skipped = y[1].sign == .minus
        #expect(
            skipped || !spec.contains("dense right-hand sides and skip a pivot whose value is zero"),
            "§5.3 says a zero is skipped; the eta of a zero was applied")
    }
}

// MARK: - Confirmations

@Suite struct ReviewLU05Step2ConfirmationTests {
    /// The index check. On 110 seeded factorizations with rows and positions shuffled apart, L
    /// is expanded by row and row (`r52DenseL`, not the helper of `SparseLUTests`), and
    /// `|L·y − b| ≤ 2(m + 2)ε · (|L|·|y| + |b|)` in every row: the bound of a substitution, so it
    /// holds as well where a row singleton's multiplier is large. The etas have the shape the
    /// sweep needs. The family has what the row's 4 × 4 has not: every kind of pivot.
    @Test func theLPartInvertsLExpandedByRowOnShuffledBases() {
        var rng = SeededGenerator(seed: 5211)
        var rowsOutOfOrder = 0, rowIsNotPosition = 0, short = 0, unbounded = 0
        var singletonsOfPositions = 0, singletonsOfRows = 0, nucleus = 0
        var largestMultiplier = 0.0, worst = 0.0
        let family = r52Family()
        for c in family {
            let (l, faults) = r52DenseL(c.lu)
            #expect(faults.isEmpty, "\(c.label): \(faults.prefix(3))")
            let rows = c.lu.pivots.map(\.row)
            if rows != rows.sorted() { rowsOutOfOrder += 1 }
            if c.lu.pivots.contains(where: { $0.row != $0.position }) { rowIsNotPosition += 1 }
            if rows.count < c.m { short += 1 }
            for (t, eta) in c.lu.etas.enumerated() {
                switch (eta.rows.isEmpty, c.lu.uRows[t].count) {
                case (true, _): singletonsOfPositions += 1
                case (false, 1): singletonsOfRows += 1
                default: nucleus += 1
                }
            }
            let largest = c.lu.etas.flatMap(\.multipliers).map(\.magnitude).max() ?? 0
            if largest > 10 { unbounded += 1 }
            largestMultiplier = max(largestMultiplier, largest)
            var unit = [Double](repeating: 0, count: c.m)
            unit[rng.integer(in: 0...(c.m - 1))] = 1
            for b in [randomVector(c.m, &rng, in: -5...5), unit] {
                var y = b
                c.lu.solveL(&y)
                #expect(y.count == c.m && y.allSatisfy(\.isFinite), "\(c.label)")
                for i in 0..<c.m {
                    var product = 0.0, size = abs(b[i])
                    for r in 0..<c.m {
                        product += l[i][r] * y[r]
                        size += abs(l[i][r] * y[r])
                    }
                    let miss = abs(product - b[i])
                    #expect(miss <= 2 * Double(c.m + 2) * Double.ulpOfOne * size, "\(c.label): row \(i) misses by \(miss)")
                    if size > 0 { worst = max(worst, miss / size) }
                }
            }
        }
        #expect(family.count == 110 && rowsOutOfOrder > 80 && rowIsNotPosition > 80 && short > 0 && unbounded > 20)
        #expect(singletonsOfPositions > 0 && singletonsOfRows > 0 && nucleus > 0)
        print(
            "review LU-05.2: \(rowsOutOfOrder) with rows out of order, \(rowIsNotPosition) with a pivot off the diagonal, "
                + "\(short) short of m; etas: \(singletonsOfPositions) empty, \(singletonsOfRows) of row singletons, \(nucleus) of the nucleus; "
                + "largest multiplier \(largestMultiplier); largest componentwise miss \(worst)")
    }

    /// The result is the forward substitution with one product and one subtraction for each
    /// entry, bit for bit, and nothing is treated as zero for being small: right-hand sides
    /// near 1, of magnitudes 1e-20 to 1e20 in one vector, and near 1e-30. So a tolerance on
    /// `y[i_t]`, on a multiplier or on the result, and a fused multiply-add, are seen
    /// (LU-10.3 changes the storage with "no behaviour change").
    @Test func theLPartIsTheForwardSubstitutionBitForBitAtEveryScale() {
        var rng = SeededGenerator(seed: 5212)
        var changed = 0
        for c in r52Family() {
            let (l, _) = r52DenseL(c.lu)
            let near = randomVector(c.m, &rng, in: -5...5)
            let spread = near.map { $0 * Foundation.pow(10, rng.uniform(in: -20...20)) }
            for b in [near, spread, near.map { $0 * 1e-30 }] {
                var y = b
                c.lu.solveL(&y)
                let reference = r52ForwardSubstitution(c.lu, l, b)
                #expect(y.map(\.bitPattern) == reference.map(\.bitPattern), "\(c.label): largest entry of b \(Vec.maxAbs(b))")
                if y != b { changed += 1 }
            }
        }
        #expect(changed > 200)
    }

    /// A multiplier far below 1 is applied: rows 1 and 2 of b meet 1e-13 and 1e-9 times 1e12.
    @Test func aSmallMultiplierIsApplied() {
        var w = R52Workspace(m: 3)
        w.pivots = [.init(row: 2, position: 0, value: 1), .init(row: 0, position: 2, value: 1), .init(row: 1, position: 1, value: 1)]
        w.lEtas = [
            .init(pivotRow: 2, rows: [1, 0], multipliers: [1e-13, 1e-9]),
            .init(pivotRow: 0, rows: [], multipliers: []), .init(pivotRow: 1, rows: [], multipliers: []),
        ]
        var y: [Double] = [0, 0, 1e12]
        SparseLU(factors: w).solveL(&y)
        #expect(y == [-(1e-9 * 1e12), -(1e-13 * 1e12), 1e12])
    }

    /// Factors short of m: the etas there are, are applied, the last one too (after m pivots
    /// the last eta is always empty, so only short factors show it). Factors with no pivot
    /// (`init(m:)`) leave the vector as it is.
    @Test func factorsShortOfMApplyTheEtasTheyHave() {
        let lu = r52ShortFactors()
        #expect(lu.pivots.count == 1 && lu.etas.count == 1 && lu.etas[0].rows.count == 2)
        // The largest entry of column 0 is −3 in row 2: the multipliers are −1/3 and −2/3.
        #expect(lu.pivots[0].row == 2)
        var y: [Double] = [1, 2, 3]
        lu.solveL(&y)
        #expect(abs(y[0] - 2) <= 1e-15 && abs(y[1] - 4) <= 1e-15 && y[2] == 3)
        var untouched: [Double] = [1, -0.0, .nan, .infinity]
        let before = untouched.map(\.bitPattern)
        SparseLU(m: 4).solveL(&untouched)
        #expect(untouched.map(\.bitPattern) == before)
        var empty: [Double] = []
        SparseLU(m: 0).solveL(&empty)
        #expect(empty.isEmpty)
    }

    /// Etas that hold ±infinity or NaN: no trap, and in every row what IEEE arithmetic gives:
    /// 0 − ∞ · 0 is NaN, 1 − ∞ · 1 is −∞, 1 − (−∞ · 1) is ∞, and a NaN stays in its row.
    @Test func anEtaThatIsNotFiniteGivesWhatIEEEGives() {
        var w = R52Workspace(m: 4)
        w.pivots = [3, 0, 2, 1].map { .init(row: $0, position: 3 - $0, value: 1) }
        w.lEtas = [.init(pivotRow: 3, rows: [0, 1, 2], multipliers: [.infinity, -.infinity, .nan])]
        w.lEtas += [0, 2, 1].map { .init(pivotRow: $0, rows: [], multipliers: []) }
        let lu = SparseLU(factors: w)
        var one: [Double] = [1, 1, 1, 1]
        lu.solveL(&one)
        #expect(one[0] == -.infinity && one[1] == .infinity && one[2].isNaN && one[3] == 1)
        var zero: [Double] = [1, 1, 1, 0]
        lu.solveL(&zero)
        #expect(zero[0].isNaN && zero[1].isNaN && zero[2].isNaN && zero[3] == 0)
    }

    /// An infinite multiplier can come out of the initializer (the author's report says none
    /// can): a finite 6 × 6 near the largest double, whose first step overflows the entry of row
    /// 2 in position 1; the row singleton 1 then pivots in that position. The initializer keeps
    /// 6 pivots and throws nothing (the open point of LU-04's fifth review), and the L part of
    /// a right-hand side that is zero in row 1 has the NaN of ∞ · 0 in row 2, which a skip of the
    /// zero would hide, as the comment of `solveL` says.
    @Test func anInfiniteMultiplierOfTheInitializerIsNotHidden() throws {
        let dense: [[Double]] = [
            [1.6e308, -1e308, 0, 0, 0, 0],
            [1e307, 1e308, 0, 0, 0, 0],
            [1.5e308, 1.5e308, 1e300, 2e300, 3e300, 5e300],
            [0, 0, 7e300, 1e300, 2e300, 3e300],
            [0, 0, 2e300, 9e300, 1e300, 4e300],
            [0, 0, 3e300, 2e300, 8e300, 1e300],
        ]
        let problem = r52Problem(rows: 6, columns: r52Columns(dense), basic: [0, 1, 2, 3, 4, 5])
        let lu = try SparseLU(basic: problem.basic, lp: problem.lp)
        #expect(lu.pivots.count == 6)
        let infinite = lu.etas.filter { $0.multipliers.contains { $0.isInfinite } }
        #expect(infinite.map(\.pivotRow) == [1] && infinite.first?.rows == [2])
        var y: [Double] = [0, 0, 1, 1, 1, 1]
        lu.solveL(&y)
        #expect(y[2].isNaN && y[0] == 0 && y[1] == 0)
    }

    /// What passing over the etas of a zero would save, counted (§5.7: a solve is O(nonzeros
    /// of the factors + m); §5.8 leaves the rest to LU-17). A basis of 20,000 rows, most of
    /// them logicals, around a nucleus of 30 and 300 row singletons: the entries of the etas
    /// are a small part of m, so the loop is bounded by m whatever b is; for the unit vectors
    /// of 40 rows most of them are applied to a zero. And the result is equal (`==`) without
    /// them: the skip moves nothing but the sign of a zero.
    @Test func theEtasOfAZeroCostLittleOnABasisOfLogicalsAndMoveNoValue() {
        let m = 20_000
        let small = r52LPLike(0, 30, 300, seed: 5213)
        // The 330 rows and positions of `small` go to the odd indices, logicals elsewhere.
        var basic = (0..<m).map { Int32(330 + $0) }
        var columns: [[(Int, Double)]] = []
        for j in 0..<330 {
            columns.append(small.lp.a.range(ofColumn: j).map { (2 * Int(small.lp.a.rowIndex[$0]) + 1, small.lp.a.values[$0]) })
        }
        for (p, j) in small.basic.enumerated() { basic[2 * p + 1] = j }
        let problem = r52Problem(rows: m, columns: columns, basic: basic)
        guard let lu = try? SparseLU(basic: problem.basic, lp: problem.lp) else {
            Issue.record("the initializer threw")
            return
        }
        let entries = lu.etas.reduce(0) { $0 + $1.rows.count }
        #expect(lu.pivots.count == m && entries > 0 && entries < m / 5)
        var applied = 0
        for r in 0..<40 {
            var y = [Double](repeating: 0, count: m)
            y[r * 16 + 1] = 1
            var skipping = y
            lu.solveL(&y)
            for eta in lu.etas where skipping[Int(eta.pivotRow)] != 0 {
                for (s, k) in eta.rows.enumerated() {
                    skipping[Int(k)] -= eta.multipliers[s] * skipping[Int(eta.pivotRow)]
                    applied += 1
                }
            }
            #expect(y == skipping)
        }
        #expect(applied < 40 * entries)
        print("review LU-05.2: \(entries) entries in the etas of \(m) rows; \(Double(applied) / 40) applied to a value that is not zero, a unit vector")
    }

    /// The length is asked by `solveL` itself, on factors with m pivots, short of m, and with
    /// none: one entry too few and one too many stop the process.
    @Test func aWrongLengthStopsTheLPartOnAnyFactors() async {
        await #expect(processExitsWith: .failure) {
            var short: [Double] = [1, 2, 3]
            SparseLU(m: 4).solveL(&short)
        }
        await #expect(processExitsWith: .failure) {
            var long: [Double] = [1, 2, 3, 4]
            r52ShortFactors().solveL(&long)
        }
    }
}
