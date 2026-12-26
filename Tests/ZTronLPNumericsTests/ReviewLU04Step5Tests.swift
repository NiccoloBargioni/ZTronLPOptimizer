// Review of step LU-04.5 (`factorize`, `fillRatio` and the pivot judge `canBePivot` of the
// sparse LU factorization), this step alone.
// `ReviewLU04Step5FindingTests`: one test per finding, red while the finding stands.
// `ReviewLU04Step5ConfirmationTests`: what the review checked and found sound that
// `SparseLUTests` does not pin, and the tests that kill the mutants the step's tests let pass.

import Foundation
import Testing
import ZTronLPCore
@testable import ZTronLPNumerics
import ZTronLPTestSupport

private typealias R5Workspace = SparseLU.Workspace

// MARK: - Helpers of this file

/// A workspace written from dense rows: every value that is not 0 is an entry (a NaN too), in
/// ascending position in a row and ascending row in a list; `largest` passes over a NaN, as
/// the build does.
private func r5Built(_ dense: [[Double]]) -> R5Workspace {
    var w = R5Workspace(m: dense.count)
    for (i, row) in dense.enumerated() {
        for (p, value) in row.enumerated() where value != 0 {
            w.rows[i].append(R5Workspace.Entry(position: Int32(p), value: value))
            w.positionRows[p].append(Int32(i))
            w.rowCount[i] += 1
            w.colCount[p] += 1
            if value.magnitude > w.largest { w.largest = value.magnitude }
        }
    }
    return w
}

/// `factorize` with the defaults row LU-05.1 names.
private func r5Factorize(_ w: inout R5Workspace, threshold: Double = 0.1, drop: Double = 1e-14, tolerance: Double = 1e-11) -> Int {
    w.factorize(pivotThreshold: threshold, dropTolerance: drop, singularityTolerance: tolerance)
}

/// Every row's entries and every position's list in another order.
private func r5Shuffled(_ w: R5Workspace, seed: UInt64) -> R5Workspace {
    var rng = SeededGenerator(seed: seed)
    var copy = w
    for i in 0..<copy.m { copy.rows[i].shuffle(using: &rng) }
    for p in 0..<copy.m { copy.positionRows[p].shuffle(using: &rng) }
    return copy
}

/// The factors without the order of the pivots or the order inside an eta or a U row: one
/// line per pivot, by bit pattern, sorted.
private func r5Lines(_ w: R5Workspace) -> [String] {
    w.pivots.indices.map { t in
        let eta = zip(w.lEtas[t].rows, w.lEtas[t].multipliers).sorted { $0.0 < $1.0 }.map { "\($0.0):\($0.1.bitPattern)" }
        let u = w.uRows[t].sorted { $0.position < $1.position }.map { "\($0.position):\($0.value.bitPattern)" }
        return "\(w.pivots[t].row) \(w.pivots[t].position) \(w.pivots[t].value.bitPattern) \(eta) \(u)"
    }.sorted()
}

/// How many values of the factors are NaN or infinite.
private func r5NonFinite(_ w: R5Workspace) -> Int {
    w.lEtas.reduce(0) { $0 + $1.multipliers.count { !$0.isFinite } } + w.uRows.reduce(0) { $0 + $1.count { !$0.value.isFinite } }
}

/// The largest |B − (what the factors and the active rows give back)|, over the largest of B.
private func r5RelativeError(_ w: R5Workspace, _ b: [[Double]]) -> Double {
    var a = w.denseMatrix()
    for t in w.pivots.indices {
        for entry in w.uRows[t] {
            let p = Int(entry.position)
            a[Int(w.pivots[t].row)][p] += entry.value
            for (k, l) in zip(w.lEtas[t].rows, w.lEtas[t].multipliers) { a[Int(k)][p] += l * entry.value }
        }
    }
    var worst = 0.0
    for i in b.indices { worst = max(worst, maxDifference(a[i], b[i])) }
    return worst / max(w.largest, .leastNormalMagnitude)
}

/// What LU-06 will read at an exit, and the invariant of `Workspace`: a list of what is wrong.
private func r5Problems(_ w: R5Workspace) -> [String] {
    var wrong: [String] = []
    var held = [Int](repeating: 0, count: w.m)
    for i in 0..<w.m {
        if w.rowCount[i] != w.rows[i].count { wrong.append("rowCount \(i)") }
        if Set(w.rows[i].map(\.position)).count != w.rows[i].count { wrong.append("row \(i) holds a position twice") }
        if !w.rowActive[i] && !w.rows[i].isEmpty { wrong.append("pivoted row \(i) holds entries") }
        for entry in w.rows[i] {
            held[Int(entry.position)] += 1
            if !w.positionActive[Int(entry.position)] { wrong.append("entry of row \(i) in a pivoted position") }
            if !w.positionRows[Int(entry.position)].contains(Int32(i)) { wrong.append("row \(i) not named") }
        }
    }
    if held != w.colCount { wrong.append("colCount") }
    let rows = Set(w.pivots.map(\.row)), positions = Set(w.pivots.map(\.position))
    if rows.count != w.pivots.count || positions.count != w.pivots.count { wrong.append("pivoted twice") }
    for i in 0..<w.m where w.rowActive[i] == rows.contains(Int32(i)) { wrong.append("rowActive \(i)") }
    for p in 0..<w.m where w.positionActive[p] == positions.contains(Int32(p)) { wrong.append("positionActive \(p)") }
    if !w.positionQueue.isEmpty || !w.rowQueue.isEmpty { wrong.append("a queue is not empty") }
    if !w.scatterLoaded.isEmpty || w.scatterMark.contains(true) || w.scatter.contains(where: { $0 != 0 }) { wrong.append("scatter") }
    // U is triangular in the pivot order, L names only rows pivoted later or never.
    var orderOfPosition = [Int](repeating: .max, count: w.m), orderOfRow = orderOfPosition
    for (t, pivot) in w.pivots.enumerated() {
        orderOfPosition[Int(pivot.position)] = t
        orderOfRow[Int(pivot.row)] = t
    }
    for t in w.pivots.indices {
        if w.uRows[t].contains(where: { orderOfPosition[Int($0.position)] < t }) { wrong.append("U row \(t)") }
        if w.lEtas[t].rows.contains(where: { orderOfRow[Int($0)] <= t }) { wrong.append("eta \(t)") }
        if !w.pivots[t].value.isFinite || w.pivots[t].value == 0 { wrong.append("pivot \(t)") }
    }
    return wrong
}

/// A random sparse matrix with small integer entries (ties of count and of magnitude, exact
/// cancellations), with a full diagonal under a random permutation unless `diagonal` is false.
private func r5Integers(order m: Int, density: Double, diagonal: Bool = true, seed: UInt64) -> [[Double]] {
    var rng = SeededGenerator(seed: seed)
    let positionOf = Array(0..<m).shuffled(using: &rng)
    var dense = [[Double]](repeating: [Double](repeating: 0, count: m), count: m)
    let values: [Double] = [1, 1, 1, -1, -1, 2, -2]
    for i in 0..<m {
        for p in 0..<m where (diagonal && p == positionOf[i]) || rng.chance(density) { dense[i][p] = values[rng.integer(in: 0...6)] }
    }
    return dense
}

/// The sources of the module, for the findings about a sentence, on one line.
private func r5Source() throws -> String {
    let file = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().appendingPathComponent("Sources/ZTronLPNumerics/SparseLU.swift")
    return try String(contentsOf: file, encoding: .utf8)
        .split(separator: "\n").map { $0.trimmingCharacters(in: CharacterSet(charactersIn: " /")) }.joined(separator: " ")
}

// MARK: - Findings

@Suite struct ReviewLU04Step5FindingTests {
    /// The doc of `factorize`: "m when B is factored. Fewer than m says … or because entries are
    /// not finite". A value that is not finite can also go into a U row (or an eta) beside a
    /// finite pivot, and then the count is m: factors that solve to NaN are reported as
    /// complete. The first matrix is finite: the step on (1, 0), multiplier −0.5, makes
    /// 1.5e308 + 0.75e308 = ∞ in (0, 1); position 2 is then a singleton of row 0, whose U row
    /// takes the ∞ along; the dense block on rows 2 to 5 goes on without it: 6 pivots of 6.
    @Test func aCountOfMSaysThatTheFactorsAreFinite() {
        let e = 1e300
        var finite = r5Built([
            [4 * e, 1.5e308, e, 0, 0, 0], [-8 * e, 1.5e308, e, 0, 0, 0],
            [0, 4 * e, 0, e, e, e], [0, e, 0, 5 * e, e, e], [0, e, 0, e, 6 * e, e], [0, e, 0, e, e, 7 * e],
        ])
        let six = r5Factorize(&finite)
        #expect(six < 6 || r5NonFinite(finite) == 0, "a finite matrix: \(six) pivots of 6, \(r5NonFinite(finite)) values of the factors not finite")
        var upper = r5Built([[2, .nan], [0, 3]])
        let two = r5Factorize(&upper)
        #expect(two < 2 || r5NonFinite(upper) == 0, "a NaN in B: \(two) pivots of 2, \(r5NonFinite(upper)) values of the factors not finite")
    }

    /// The doc of `fillRatio`: "It is 1 when no step fills, above 1 with fill". A step can
    /// fill and cancel: `aStepThatFillsAndCancelsCanLeaveTheRatioBelowOne` has one fill and a
    /// ratio of 16/17.
    @Test func theCommentOfFillRatioSaysAboveOneWithFill() throws {
        let sentence = try r5Source().contains("It is 1 when no step fills, above 1 with fill")
        #expect(!sentence, "the sentence stands")
    }

    /// `canBePivot` refuses an infinity since this step; the comments of its callers still
    /// list what it refuses without it.
    @Test func theCommentsOfTheCallersNameTheInfinity() throws {
        let text = try r5Source()
        let eliminate = text.contains("eliminates nothing (E8 (d)); a NaN; a magnitude below `floor`)")
        let sparsest = text.contains("those whose largest active entry (`columnMax`) is not zero and not below `floor` in magnitude (`canBePivot`)")
        #expect(!eliminate && !sparsest, "eliminate: \(eliminate), sparsestPositions: \(sparsest)")
    }
}

// MARK: - Confirmations

@Suite struct ReviewLU04Step5ConfirmationTests {
    /// 60 random matrices (order 4 to 160, the densities of `randomBasesMatchDenseSolve`) and
    /// 48 LP-like bases (logicals, short columns with coefficients from 1e-4 to 1e4, two long
    /// rows): m pivots wherever `DenseLUBasis` finds no singularity, B back to 1e-10 relative,
    /// and every multiplier of a step that updates at most 10. The other way they differ: 7
    /// LP-like bases that the dense factorization refuses are factored here. They are not
    /// singular (exact arithmetic on their entries; condition numbers 5e12 to 2e17): §5.2
    /// measures a position against the largest entry of B, and none is below 1e-11 of it.
    @Test func theCountIsMWhereTheDenseFactorizationSaysNonsingular() {
        var cases: [(String, [Int32], CompiledLP)] = []
        let sizes: [(Int, Double)] = [(4, 0.5), (12, 0.05), (12, 0.9), (40, 0.1), (40, 0.6), (90, 0.03), (90, 0.3), (160, 0.02), (160, 0.15), (60, 0.2)]
        for (m, density) in sizes {
            for trial in 0..<(m <= 40 ? 8 : 4) {
                let seed = UInt64(91_000 + m * 100 + trial * 7) &+ UInt64(density * 1000)
                if trial % 2 == 0 {
                    let lp = matrixLP(rows: m, density: density, seed: seed)
                    cases.append(("dominant m=\(m) d=\(density) \(trial)", mixedBasis(lp, structural: [1, 0.7, 0.4, 1][trial / 2], seed: seed), lp))
                } else {
                    // Uniform entries, no dominant one: the threshold has work to do.
                    var rng = SeededGenerator(seed: seed)
                    var entries: [(row: Int, col: Int, value: Double)] = []
                    for j in 0..<m { for i in 0..<m where i == j || rng.chance(density) {
                        entries.append((i, j, rng.uniform(in: -1...1)))
                    } }
                    cases.append(("uniform m=\(m) d=\(density) \(trial)", (0..<m).map { Int32($0) }, r5LP(m, m, entries)))
                }
            }
        }
        for trial in 0..<48 {
            var rng = SeededGenerator(seed: UInt64(5_000 + trial))
            let m = [10, 30, 60, 90][trial % 4]
            // Two of three bases take, for each row, its logical or its own column.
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
                cases.append(("LP-like \(trial) m=\(m)", basic.shuffled(using: &rng), r5LP(m, m, entries)))
                continue
            }
            let logicals = Array(0..<m).shuffled(using: &rng).prefix(m * [2, 5, 7][trial % 3] / 10).map { Int32(m + $0) }
            let structurals = Array(0..<m).shuffled(using: &rng).prefix(m - logicals.count).map { Int32($0) }
            cases.append(("LP-like \(trial) m=\(m)", (Array(logicals) + structurals).shuffled(using: &rng), r5LP(m, m, entries)))
        }
        var nonsingular = 0, singular = 0, worstError = 0.0, worstStep = 0.0, worstSingleton = 0.0
        var falseAlarms: [String] = [], denseOnly = 0
        for (label, basic, lp) in cases {
            var w = R5Workspace(basic: basic, lp: lp)
            let b = w.denseMatrix()
            let count = r5Factorize(&w)
            var dense = DenseLUBasis()
            var isSingular = false
            do { try dense.refactor(basic: basic, lp: lp) } catch { isSingular = true }
            if isSingular { singular += 1 } else { nonsingular += 1 }
            if count < lp.m && !isSingular { falseAlarms.append("\(label): \(count) of \(lp.m)") }
            if count == lp.m && isSingular { denseOnly += 1 }
            #expect(r5Problems(w) == [], "\(label)")
            worstError = max(worstError, r5RelativeError(w, b))
            for t in w.pivots.indices {
                let largest = w.lEtas[t].multipliers.reduce(0) { max($0, $1.magnitude) }
                if w.uRows[t].count > 1 { worstStep = max(worstStep, largest) } else { worstSingleton = max(worstSingleton, largest) }
            }
        }
        #expect(falseAlarms == [], "short of m where the dense factorization is complete")
        #expect(worstError <= 1e-10, "relative error \(worstError)")
        #expect(worstStep <= 10 * (1 + 1e-15), "multiplier \(worstStep)")
        #expect(nonsingular >= 80 && singular >= 5, "\(nonsingular) nonsingular, \(singular) singular")
        print("R5 family: \(nonsingular) nonsingular, \(singular) singular (\(denseOnly) of them factored here), error \(worstError), multipliers \(worstStep) in steps and \(worstSingleton) in row singletons")
    }

    /// For a matrix factored completely the factors do not depend on the order inside the rows
    /// or the lists: 20 shuffles each of integer matrices with ties, cancellations and fill
    /// into stale namings. On the singular ones the count, the fill ratio and the number of
    /// entries left do not depend on it either (which position is left can: finding F3).
    @Test func aCompleteFactorizationDoesNotDependOnTheOrderOfTheLists() {
        var complete = 0, short = 0, below = 0, doubled = 0, otherOrder = 0, differentFactors = 0
        for trial in 0..<60 {
            let m = [4, 6, 9, 14, 20, 26][trial % 6]
            let built = r5Built(r5Integers(order: m, density: [2.0, 3, 4.5][trial % 3] / Double(m), diagonal: trial % 4 != 0, seed: UInt64(300 + trial)))
            var reference = built
            let count = r5Factorize(&reference)
            let lines = r5Lines(reference)
            if count == m { complete += 1 } else { short += 1 }
            if reference.fillRatio < 1 && count == m { below += 1 }
            if reference.positionRows.contains(where: { Set($0).count != $0.count }) { doubled += 1 }
            var different: [String] = []
            for shuffle in 0..<20 {
                var mixed = r5Shuffled(built, seed: UInt64(trial * 100 + shuffle))
                let again = r5Factorize(&mixed)
                if again != count || mixed.fillRatio != reference.fillRatio { different.append("shuffle \(shuffle): \(again) of \(count), ratio \(mixed.fillRatio)") }
                if mixed.rowCount.reduce(0, +) != reference.rowCount.reduce(0, +) { different.append("shuffle \(shuffle): entries left") }
                if r5Lines(mixed) != lines { if count == m { different.append("shuffle \(shuffle): other factors") } else { differentFactors += 1 } }
                if mixed.pivots.map(\.row) != reference.pivots.map(\.row) { otherOrder += 1 }
                if !r5Problems(mixed).isEmpty { different.append("shuffle \(shuffle): \(r5Problems(mixed))") }
            }
            #expect(different == [], "trial \(trial), m = \(m)")
        }
        #expect(complete >= 20 && short >= 5 && doubled >= 5, "\(complete) complete, \(short) short, \(doubled) with a doubled naming")
        print("R5 order: \(complete) complete (\(below) with a ratio below 1), \(short) short, \(doubled) with a doubled naming, \(otherOrder) of 1200 in another order, \(differentFactors) singular shuffles with other factors")
    }

    /// Singleton pivots taken by hand before the call are nonzeros of B on both sides of the
    /// ratio: the ratio is that of the call on the fresh workspace.
    @Test func pivotsTakenBeforeTheCallCountInTheRatioAndInTheResult() {
        let dense: [[Double]] = [[5, 1, 0, 0, 2], [0, 1, 1, 0, 0], [0, 0, 1, 1, 0], [0, 1, 0, 1, 0], [0, 3, 0, 0, 7]]
        var fresh = r5Built(dense)
        var started = r5Built(dense)
        started.seedSingletonQueues()
        let taken = started.runSingletons()
        #expect(taken == 2)
        let whole = r5Factorize(&fresh)
        let rest = r5Factorize(&started)
        #expect(whole == 5 && rest == 5)
        #expect(r5Lines(fresh) == r5Lines(started))
        #expect(fresh.fillRatio == 12.0 / 11.0 && started.fillRatio == fresh.fillRatio, "\(fresh.fillRatio), \(started.fillRatio)")
    }

    /// The floor is relative to the largest entry of B in the step as in the search: a matrix
    /// of entries near 1e-13 with no singleton is factored (no drop).
    @Test func theFloorOfTheStepIsRelativeToTheLargestEntryOfB() {
        var tiny = r5Built([[2e-13, 1e-13], [1e-13, 2e-13]])
        let count = r5Factorize(&tiny, drop: 0)
        #expect(count == 2)
        #expect(r5Problems(tiny) == [])
    }

    /// Arguments nobody checks: nothing traps and the loop ends, on a matrix with a singleton
    /// phase and a nucleus. A NaN or infinite floor gives no pivot; a threshold that is NaN or
    /// above 1 stops after the singletons unless a position's ratio allows it; a drop tolerance
    /// that is NaN drops exact zeros only; an infinite one drops every computed value.
    @Test func unusualArgumentsNeitherTrapNorSpin() {
        let dense: [[Double]] = [[5, 1, 0, 0, 2], [0, 1, 1, 0, 0], [0, 0, 1, 1, 0], [0, 1, 0, 1, 0], [0, 3, 0, 0, 7]]
        let rows: [(threshold: Double, drop: Double, tolerance: Double, pivots: Int)] = [
            (.nan, 1e-14, 1e-11, 2), (1.5, 1e-14, 1e-11, 2), (.infinity, 1e-14, 1e-11, 2), (0, 1e-14, 1e-11, 5), (-1, 1e-14, 1e-11, 5), (1, 1e-14, 1e-11, 5),
            (0.1, .nan, 1e-11, 5), (0.1, -1, 1e-11, 5), (0.1, .infinity, 1e-11, 5),
            (0.1, 1e-14, .nan, 0), (0.1, 1e-14, .infinity, 0), (0.1, 1e-14, -1, 5), (0.1, 1e-14, 0, 5), (0.1, 1e-14, 1.5, 0),
        ]
        for row in rows {
            var w = r5Built(dense)
            let count = r5Factorize(&w, threshold: row.threshold, drop: row.drop, tolerance: row.tolerance)
            #expect(count == row.pivots, "\(row)")
            #expect(r5Problems(w) == [], "\(row)")
            #expect(w.fillRatio.isFinite, "\(row)")
        }
    }

    /// The change of `canBePivot` touches no finite value: it is the judge of LU-02 there; and
    /// `columnMax`, which does not ask it, still reports an infinity.
    @Test func theJudgeOfFiniteValuesIsTheOneOfLU02() {
        let magnitudes: [Double] = [0, -0.0, .leastNonzeroMagnitude, .leastNormalMagnitude, 1e-300, 1e-14, 1, -1, 1e300, .greatestFiniteMagnitude, -.greatestFiniteMagnitude, .nan]
        let floors: [Double] = [0, -1, .leastNonzeroMagnitude, 1e-11, 1, .greatestFiniteMagnitude, .infinity, .nan]
        for value in magnitudes {
            for floor in floors {
                let before = value.magnitude > 0 && value.magnitude >= floor
                #expect(R5Workspace.canBePivot(value, floor: floor) == before, "\(value), floor \(floor)")
            }
        }
        var w = r5Built([[1, 2], [3, 4]])
        w.rows[1][0].value = -.infinity
        #expect(w.columnMax(0) == .infinity)
        let choice = w.choosePivot(singularityTolerance: 1e-11)
        #expect(choice.map { "\($0.row) \($0.position)" } == "1 1", "the position with the infinity has no candidate, the other keeps its own")
    }

    /// A step can fill while the ratio stays below 1 (the numbers of the finding on the
    /// comment of `fillRatio`), and the ratio is the count of the factors all the same.
    @Test func aStepThatFillsAndCancelsCanLeaveTheRatioBelowOne() {
        let dense: [[Double]] = [[-1, 0, 2, -1, -2], [2, 0, -1, -1, 0], [0, -1, -1, 0, -2], [1, 0, 0, 1, 2], [-2, -1, 0, -2, 1]]
        var w = r5Built(dense)
        let count = r5Factorize(&w)
        #expect(count == 5)
        // Fill: an entry of U, or a multiplier, where B holds a zero.
        var fills = 0
        for t in w.pivots.indices {
            fills += w.uRows[t].count { dense[Int(w.pivots[t].row)][Int($0.position)] == 0 }
            fills += w.lEtas[t].rows.count { dense[Int($0)][Int(w.pivots[t].position)] == 0 }
        }
        #expect(fills == 1)
        #expect(w.fillRatio == 16.0 / 17.0, "\(w.fillRatio)")
    }
}

/// A problem that is its matrix alone.
private func r5LP(_ m: Int, _ n: Int, _ entries: [(row: Int, col: Int, value: Double)]) -> CompiledLP {
    CompiledLP(
        a: SparseCSC.fromTriplets(rows: m, cols: n, entries), c: [Double](repeating: 0, count: n),
        xl: [Double](repeating: 0, count: n), xu: [Double](repeating: inf, count: n),
        rl: [Double](repeating: 0, count: m), ru: [Double](repeating: 1, count: m))
}
