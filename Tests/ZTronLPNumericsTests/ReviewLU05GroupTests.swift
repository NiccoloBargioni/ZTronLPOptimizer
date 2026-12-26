// Review of the whole group LU-05 (`SparseLU`: the initializer from a basis and the base
// solves `ftran` and `btran`), after the five step reviews. What is here is what crosses the
// steps and no test of the group or of a step review pins: the two solves as a pair against
// the matrix itself on LP-like bases, the pair against `DenseLUBasis`, the solves under a
// scaling by powers of two, the guards any repair of the false "singular" has to keep, and
// the mutants of the group that the whole suite let pass.
//
// The review has no new finding with a test (the false "singular" is step 1's and LU-04's;
// its measured picture and the one recommendation are in `report.md`, point 3), so there is
// no suite `ReviewLU05GroupFindingTests`. The bases, the residuals and the reference loops
// are this file's own: nothing of `SparseLUTests.swift` or of `denseSolve` is used.

import Foundation
import Testing
import ZTronLPCore
@testable import ZTronLPNumerics

#if canImport(Darwin)
import Darwin
#endif

// MARK: - A seeded generator (SplitMix64)

private struct G5Random {
    var state: UInt64
    /// The seed goes through the mixer once, so that neighbouring seeds give unrelated streams.
    init(_ seed: UInt64) {
        state = seed
        state = next() ^ 0x0123_4567_89AB_CDEF
    }
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
    /// Uniform in [0, 1).
    mutating func unit() -> Double { Double(next() >> 11) * 0x1p-53 }
    /// Uniform in 0..<n, n > 0.
    mutating func below(_ n: Int) -> Int { Int(next() % UInt64(n)) }
    mutating func chance(_ p: Double) -> Bool { unit() < p }
    mutating func shuffle<T>(_ a: inout [T]) {
        if a.count < 2 { return }
        for i in stride(from: a.count - 1, to: 0, by: -1) { a.swapAt(i, below(i + 1)) }
    }
}

// MARK: - An LP-like basis as its columns

private typealias G5Entry = (row: Int32, value: Double)

/// The n structural columns of a constraint matrix A (rows ascending inside a column) and a
/// basis of [A −I]: `basic[p]` is the column in position p (n + i is the logical of row i).
private struct G5Basis {
    var m: Int
    var n: Int
    var columns: [[G5Entry]]
    var basic: [Int32]
    var nucleus = 0

    /// The basis matrix by position: column p of B as (row, value); a logical is (i, −1).
    /// Written from the same numbers as the problem and never read back from it.
    func basisColumns() -> [[G5Entry]] {
        basic.map { j in Int(j) < n ? columns[Int(j)] : [(row: Int32(Int(j) - n), value: -1.0)] }
    }

    func lp() -> CompiledLP {
        var entries: [(row: Int, col: Int, value: Double)] = []
        for (j, column) in columns.enumerated() {
            for entry in column { entries.append((row: Int(entry.row), col: j, value: entry.value)) }
        }
        return CompiledLP(
            a: SparseCSC.fromTriplets(rows: m, cols: n, entries), c: [Double](repeating: 0, count: n),
            xl: [Double](repeating: 0, count: n), xu: [Double](repeating: .infinity, count: n),
            rl: [Double](repeating: 0, count: m), ru: [Double](repeating: 0, count: m))
    }

    /// R·A·C: row i times `rows[i]`, structural column j times `columns[j]` (exact with powers
    /// of two).
    func scaled(rows r: [Double], columns c: [Double]) -> G5Basis {
        var copy = self
        for j in 0..<n {
            for k in copy.columns[j].indices {
                let i = Int(copy.columns[j][k].row)
                copy.columns[j][k].value = (r[i] * copy.columns[j][k].value) * c[j]
            }
        }
        return copy
    }

    var structuralPositions: [Int] { basic.indices.filter { Int(basic[$0]) < n } }
}

/// An LP-like basis of order m. Hidden order of rows and positions: a column chain C (45% of
/// the positions; each has its own row and otherwise entries in earlier rows of C: logical
/// columns, 60% of it, singleton and short columns), a row chain R (25%; each row has its own
/// position and otherwise entries in earlier positions of R; its positions also reach the
/// rows of the nucleus and of C) and a nucleus N (the rest; sparse, its transversal not
/// dominant). A few long rows and long columns. Every structural entry is a core value of
/// order 1 times 10^(ρ_i + γ_j), ρ of its row and γ of its column each uniform in
/// ±decades / 4: the units of an LP that nobody scaled. Then rows, positions and column
/// numbers are shuffled apart, so a pivot's row is not its position.
private func g5LPLike(m: Int, seed: UInt64, decades: Double) -> G5Basis {
    var rng = G5Random(seed)
    let c = min(m, Int((Double(m) * 0.45).rounded()))
    let r = min(m - c, Int((Double(m) * 0.25).rounded()))
    let k = m - c - r
    let unitShare = 0.35
    func own(_ rng: inout G5Random) -> Double {
        let sign: Double = rng.chance(0.5) ? 1 : -1
        if rng.chance(unitShare) { return sign }
        return sign * (1 + 9 * rng.unit())
    }
    func side(_ rng: inout G5Random) -> Double {
        let sign: Double = rng.chance(0.5) ? 1 : -1
        if rng.chance(unitShare) { return sign }
        return sign * (0.05 + 0.95 * rng.unit())
    }
    func value(_ rng: inout G5Random) -> Double {
        let sign: Double = rng.chance(0.5) ? 1 : -1
        if rng.chance(unitShare) { return sign }
        return sign * pow(10, 2 * rng.unit() - 1)
    }
    var hidden = [[Int: Double]](repeating: [:], count: m)
    var isLogical = [Bool](repeating: false, count: m)
    for h in 0..<c {
        if rng.chance(0.6) {
            isLogical[h] = true
            hidden[h][h] = -1
            continue
        }
        hidden[h][h] = own(&rng)
        if h > 0 { for _ in 0..<rng.below(3) { hidden[h][rng.below(h)] = side(&rng) } }
    }
    for h in c..<(c + r) {
        hidden[h][h] = own(&rng)
        let later = m - h - 1
        if later > 0 { for _ in 0..<rng.below(3) { hidden[h][h + 1 + rng.below(later)] = side(&rng) } }
        if c > 0 { for _ in 0..<rng.below(2) { hidden[h][rng.below(c)] = side(&rng) } }
    }
    for h in (c + r)..<m {
        hidden[h][h] = value(&rng)
        if k > 1 {
            for _ in 0..<(1 + rng.below(4)) {
                let row = c + r + rng.below(k)
                if row != h { hidden[h][row] = value(&rng) }
            }
        }
        if c > 0 { for _ in 0..<rng.below(3) { hidden[h][rng.below(c)] = side(&rng) } }
    }
    // The long rows.
    if c >= 2 {
        let row = rng.below(c / 2 + 1)
        for h in (row + 1)..<m where !isLogical[h] && rng.chance(0.3) { hidden[h][row] = side(&rng) }
    }
    if k >= 2 {
        let row = c + r + rng.below(k)
        for h in (c + r)..<m where h != row && rng.chance(0.6) { hidden[h][row] = value(&rng) }
    }
    if r >= 4 {
        let row = c + r - 1 - rng.below(r / 4)
        for h in c..<row where rng.chance(0.3) { hidden[h][row] = side(&rng) }
    }
    // The long columns.
    if r >= 4 {
        let h = c + rng.below(r / 4)
        for row in (h + 1)..<m where rng.chance(0.3) { hidden[h][row] = side(&rng) }
    }
    if k >= 2 {
        let h = c + r + rng.below(k)
        for row in (c + r)..<m where row != h && rng.chance(0.5) { hidden[h][row] = value(&rng) }
    }
    var rowOf = Array(0..<m)
    var positionOf = Array(0..<m)
    rng.shuffle(&rowOf)
    rng.shuffle(&positionOf)
    let structural = (0..<m).filter { !isLogical[$0] }
    let extra = Int((Double(m) * 0.5).rounded())
    let n = structural.count + extra
    var numbers = Array(0..<n)
    rng.shuffle(&numbers)
    var columns = [[G5Entry]](repeating: [], count: n)
    var basic = [Int32](repeating: 0, count: m)
    // The units, from a stream of their own: the core is the same matrix at every `decades`.
    var units = G5Random(seed ^ 0x5EED_0F_0417_5CA1E)
    let rowUnit: [Double] = (0..<m).map { _ in decades == 0 ? 1 : pow(10, decades * (units.unit() - 0.5) / 2) }
    let columnUnit: [Double] = (0..<n).map { _ in decades == 0 ? 1 : pow(10, decades * (units.unit() - 0.5) / 2) }
    for (index, h) in structural.enumerated() {
        let j = numbers[index]
        var column: [G5Entry] = []
        for (hiddenRow, core) in hidden[h] {
            let i = rowOf[hiddenRow]
            column.append((row: Int32(i), value: core * rowUnit[i] * columnUnit[j]))
        }
        column.sort { $0.row < $1.row }
        columns[j] = column
        basic[positionOf[h]] = Int32(j)
    }
    for h in 0..<m where isLogical[h] { basic[positionOf[h]] = Int32(n + rowOf[h]) }
    for index in structural.count..<n where m > 0 {
        var picked: [Int: Double] = [:]
        for _ in 0..<(1 + rng.below(3)) { picked[rng.below(m)] = value(&rng) }
        let j = numbers[index]
        var column: [G5Entry] = []
        for (i, core) in picked { column.append((row: Int32(i), value: core * rowUnit[i] * columnUnit[j])) }
        column.sort { $0.row < $1.row }
        columns[j] = column
    }
    return G5Basis(m: m, n: n, columns: columns, basic: basic, nucleus: k)
}

private func g5RightHandSide(_ m: Int, _ rng: inout G5Random, decades: Double) -> [Double] {
    var b: [Double] = []
    for _ in 0..<m {
        let sign: Double = rng.chance(0.5) ? 1 : -1
        let size: Double = 1 + 9 * rng.unit()
        b.append(sign * size * pow(10, decades * (rng.unit() - 0.5)))
    }
    return b
}

// MARK: - Residuals in twice the working precision

/// A sum of products kept as an unevaluated pair (Ogita, Rump, Oishi: Dot2), with the sum of
/// the products' magnitudes beside it.
private struct G5Sum {
    var hi = 0.0
    var lo = 0.0
    var magnitudes = 0.0
    mutating func add(_ a: Double, _ b: Double) {
        let p = a * b
        let e = (-p).addingProduct(a, b)
        add(p)
        lo += e
        magnitudes += p.magnitude
    }
    mutating func add(_ a: Double) {
        let s = hi + a
        let bb = s - hi
        lo += (hi - (s - bb)) + (a - bb)
        hi = s
    }
    var value: Double { hi + lo }
}

/// For B·x = b, B by position: the componentwise backward error, the largest over the rows of
/// |B·x − b| / (|B|·|x| + |b|).
private func g5BackwardError(_ b: [[G5Entry]], x: [Double], rhs: [Double]) -> Double {
    let m = rhs.count
    var sums = [G5Sum](repeating: G5Sum(), count: m)
    for (p, column) in b.enumerated() {
        for entry in column { sums[Int(entry.row)].add(entry.value, x[p]) }
    }
    var worst = 0.0
    for i in 0..<m {
        sums[i].add(-rhs[i])
        let residual = sums[i].value.magnitude
        let scale = sums[i].magnitudes + rhs[i].magnitude
        if residual.isNaN || scale.isNaN { return .nan }
        if residual > 0 { worst = max(worst, scale > 0 ? residual / scale : .infinity) }
    }
    return worst
}

/// For Bᵀ·w = c: the same, over the positions.
private func g5BackwardErrorTransposed(_ b: [[G5Entry]], w: [Double], rhs: [Double]) -> Double {
    var worst = 0.0
    for (p, column) in b.enumerated() {
        var sum = G5Sum()
        for entry in column { sum.add(entry.value, w[Int(entry.row)]) }
        sum.add(-rhs[p])
        let residual = sum.value.magnitude
        let scale = sum.magnitudes + rhs[p].magnitude
        if residual.isNaN || scale.isNaN { return .nan }
        if residual > 0 { worst = max(worst, scale > 0 ? residual / scale : .infinity) }
    }
    return worst
}

private func g5Largest(_ v: [Double]) -> Double { v.reduce(0) { max($0, $1.magnitude) } }

private func g5SameBits(_ a: [Double], _ b: [Double]) -> Bool {
    a.count == b.count && zip(a, b).allSatisfy { $0.bitPattern == $1.bitPattern }
}

// MARK: - The loops of §5.3, written again

/// `ftran` as §5.3 writes it, on the stored factors, every sum a running subtraction in the
/// order of storage: for t = 1…m, `y[k] −= l_k · y[i_t]`; then for t = m…1,
/// `x[j_t] = (y[i_t] − Σ v · x[j]) / u_t`.
private func g5ReferenceFtran(_ lu: SparseLU, _ b: [Double]) -> [Double] {
    var y = b
    var t = 0
    while t < lu.etas.count {
        let eta = lu.etas[t]
        let head = y[Int(eta.pivotRow)]
        var s = 0
        while s < eta.rows.count {
            let k = Int(eta.rows[s])
            y[k] = y[k] - eta.multipliers[s] * head
            s += 1
        }
        t += 1
    }
    var x = [Double](repeating: 0, count: lu.m)
    t = lu.pivots.count - 1
    while t >= 0 {
        let pivot = lu.pivots[t]
        var rest = y[Int(pivot.row)]
        var s = 0
        while s < lu.uRows[t].count {
            let entry = lu.uRows[t][s]
            if entry.position != pivot.position { rest = rest - entry.value * x[Int(entry.position)] }
            s += 1
        }
        x[Int(pivot.position)] = rest / pivot.value
        t -= 1
    }
    return x
}

/// `btran` as §5.3 writes it: for t = 1…m, `v_t = c[j_t] / u_t`, `c[j] −= v · v_t`,
/// `w[i_t] = v_t`; then for t = m…1, `w[i_t] −= Σ l_k · w[k]`, a running subtraction.
private func g5ReferenceBtran(_ lu: SparseLU, _ c: [Double]) -> [Double] {
    var rest = c
    var w = [Double](repeating: 0, count: lu.m)
    var t = 0
    while t < lu.pivots.count {
        let pivot = lu.pivots[t]
        let v = rest[Int(pivot.position)] / pivot.value
        var s = 0
        while s < lu.uRows[t].count {
            let entry = lu.uRows[t][s]
            if entry.position != pivot.position { rest[Int(entry.position)] = rest[Int(entry.position)] - entry.value * v }
            s += 1
        }
        w[Int(pivot.row)] = v
        t += 1
    }
    t = lu.etas.count - 1
    while t >= 0 {
        let eta = lu.etas[t]
        var sum = w[Int(eta.pivotRow)]
        var s = 0
        while s < eta.rows.count {
            sum = sum - eta.multipliers[s] * w[Int(eta.rows[s])]
            s += 1
        }
        w[Int(eta.pivotRow)] = sum
        t -= 1
    }
    return w
}

// MARK: - Singular bases made from healthy ones

/// A basis that is singular exactly: a structural position takes a copy of another
/// position's column (`twice`: the copy times 2). nil with fewer than two structural columns.
private func g5MadeSingular(_ g: G5Basis, twice: Bool, _ rng: inout G5Random) -> G5Basis? {
    var order = g.structuralPositions
    guard order.count >= 2 else { return nil }
    rng.shuffle(&order)
    var s = g
    let source = g.columns[Int(g.basic[order[0]])]
    s.columns.append(source.map { (row: $0.row, value: (twice ? 2 : 1) * $0.value) })
    s.n += 1
    // The logicals are numbered after the structural columns: they move up by one.
    for p in s.basic.indices where Int(s.basic[p]) >= g.n { s.basic[p] += 1 }
    s.basic[order[1]] = Int32(s.n - 1)
    return s
}

@Suite struct ReviewLU05GroupConfirmationTests {
    // MARK: Point 1: the pair against the matrix itself

    /// 26 LP-like bases of order 30 to 250 whose magnitudes spread over four decades (rows
    /// and columns in their own units), two dense right-hand sides each. `ftran` of b by row
    /// is x by position and `btran` of c by position is w by row: the componentwise backward
    /// error |B·x − b| / (|B|·|x| + |b|) against B as this file wrote it, residuals in twice
    /// the working precision, stays below 1e-12 (here 1.9e-14 for `ftran` and 4.1e-14 for
    /// `btran`; measured in release on 230 such bases up to order 2,000: 1.3e-11 and
    /// 2.6e-12, about 30 times m·ε at the top, where the elimination's drops begin to
    /// count). Nearly every pivot has its row off its position, so a mistake of row against
    /// position at either end of either solve cannot pass.
    @Test func thePairSolvesLPLikeBasesAgainstTheMatrixItself() {
        var pivots = 0
        var offDiagonal = 0
        var worstF = 0.0
        var worstB = 0.0
        var bases = 0
        for (m, seeds) in [(30, 10), (60, 8), (120, 5), (250, 3)] {
            for seed in 0..<seeds {
                let g = g5LPLike(m: m, seed: UInt64(100_000 + m * 131 + seed), decades: 4)
                let columns = g.basisColumns()
                guard let lu = try? SparseLU(basic: g.basic, lp: g.lp()) else {
                    Issue.record("m=\(m) seed=\(seed): the initializer threw")
                    continue
                }
                bases += 1
                pivots += lu.pivots.count
                offDiagonal += lu.pivots.filter { $0.row != $0.position }.count
                var rng = G5Random(UInt64(7_000_000 + m * 17 + seed))
                for decades in [4.0, 0.0] {
                    let b = g5RightHandSide(m, &rng, decades: decades)
                    var x = b
                    lu.ftran(&x)
                    let omegaF = g5BackwardError(columns, x: x, rhs: b)
                    #expect(omegaF <= 1e-12, "m=\(m) seed=\(seed): ftran, backward error \(omegaF)")
                    if omegaF > worstF || omegaF.isNaN { worstF = omegaF }
                    var w = b
                    lu.btran(&w)
                    let omegaB = g5BackwardErrorTransposed(columns, w: w, rhs: b)
                    #expect(omegaB <= 1e-12, "m=\(m) seed=\(seed): btran, backward error \(omegaB)")
                    if omegaB > worstB || omegaB.isNaN { worstB = omegaB }
                }
            }
        }
        #expect(bases == 26)
        #expect(Double(offDiagonal) > 0.9 * Double(pivots), "\(offDiagonal) of \(pivots) pivots off the diagonal")
        print("REVIEW pair: \(bases) bases, \(offDiagonal) of \(pivots) pivots with row != position; worst componentwise backward error ftran \(worstF), btran \(worstB)")
    }

    // MARK: Point 2: against the dense path

    /// The two factorizations on the same LP-like bases (order 30 to 120, four decades): the
    /// results agree to what the conditioning allows. The allowance: with κ₁ = ‖B‖₁·‖B⁻¹‖₁
    /// (B⁻¹ column by column from `ftran` of the unit vectors), max|x_s − x_d| is at most
    /// κ₁ · ε · max|x_s|, for both solves (measured in release on 230 bases, 920 solves: at
    /// most 0.012 of that). Orders of the result are the same: by position from `ftran`, by
    /// row from `btran`.
    @Test func sparseAndDenseAgreeToTheConditioningsAllowance() {
        var compared = 0
        var worst = 0.0
        for (m, seeds) in [(30, 6), (60, 4), (120, 2)] {
            for seed in 0..<seeds {
                let g = g5LPLike(m: m, seed: UInt64(100_000 + m * 131 + seed), decades: 4)
                let lp = g.lp()
                guard let lu = try? SparseLU(basic: g.basic, lp: lp) else {
                    Issue.record("m=\(m) seed=\(seed): the sparse initializer threw")
                    continue
                }
                var dense = DenseLUBasis()
                do throws(NumericalError) {
                    try dense.refactor(basic: g.basic, lp: lp)
                } catch {
                    Issue.record("m=\(m) seed=\(seed): the dense factorization threw \(error)")
                    continue
                }
                var normB = 0.0
                for column in g.basisColumns() { normB = max(normB, column.reduce(0) { $0 + $1.value.magnitude }) }
                var normInverse = 0.0
                for k in 0..<m {
                    var e = [Double](repeating: 0, count: m)
                    e[k] = 1
                    lu.ftran(&e)
                    normInverse = max(normInverse, e.reduce(0) { $0 + $1.magnitude })
                }
                let allowance = normB * normInverse * Double.ulpOfOne
                var rng = G5Random(UInt64(7_000_000 + m * 17 + seed))
                let b = g5RightHandSide(m, &rng, decades: 4)
                var xs = b
                lu.ftran(&xs)
                var xd = b
                dense.ftran(&xd)
                var ws = b
                lu.btran(&ws)
                var wd = b
                dense.btran(&wd)
                let apartX = g5Largest(zip(xs, xd).map { $0 - $1 }) / g5Largest(xs)
                let apartW = g5Largest(zip(ws, wd).map { $0 - $1 }) / g5Largest(ws)
                #expect(apartX <= allowance, "m=\(m) seed=\(seed): ftran apart by \(apartX), allowance \(allowance)")
                #expect(apartW <= allowance, "m=\(m) seed=\(seed): btran apart by \(apartW), allowance \(allowance)")
                worst = max(worst, apartX / allowance, apartW / allowance)
                compared += 1
            }
        }
        #expect(compared == 12)
        print("REVIEW dense: \(compared) bases, largest difference over the allowance \(worst)")
    }

    /// Where the two part, for LU-07 and LU-08. Before anything is factored `DenseLUBasis`
    /// leaves a vector alone; `SparseLU(m:)`, "the factors of no matrix", is neither that nor
    /// the all-logical basis (which returns −b): both solves return zeros, silently. And on a
    /// column named twice the dense path says where (a position and a row for the repair of
    /// `SimplexEngine.refactorize`), the sparse path, until LU-06.2, nothing: the engine then
    /// goes to the all-logical basis at once.
    @Test func whereTheConventionsOfTheTwoFactorizationsPart() throws {
        let b: [Double] = [1, 2, 3]
        let none = SparseLU(m: 3)
        #expect(none.m == 3 && none.pivots.isEmpty && none.etas.isEmpty && none.uRows.isEmpty)
        var x = b
        none.ftran(&x)
        var w = b
        none.btran(&w)
        #expect(g5SameBits(x, [0, 0, 0]) && g5SameBits(w, [0, 0, 0]), "the factors of no matrix: \(x), \(w)")
        // The all-logical basis of the same order: −b.
        let problem = G5Basis(m: 3, n: 1, columns: [[(row: 0, value: 2), (row: 1, value: 1)]], basic: [1, 2, 3])
        let logical = try SparseLU(basic: problem.basic, lp: problem.lp())
        var negated = b
        logical.ftran(&negated)
        #expect(negated == [-1, -2, -3])
        // The dense path before its first `refactor`: the vector as it was.
        var dense = DenseLUBasis()
        var untouched = b
        dense.ftran(&untouched)
        #expect(untouched == b)

        // A column named twice.
        let repeated = G5Basis(
            m: 3, n: 2, columns: [[(row: 0, value: 2), (row: 1, value: 1)], [(row: 2, value: 1)]], basic: [0, 0, 1])
        let lp = repeated.lp()
        var sparseError: NumericalError?
        do throws(NumericalError) {
            _ = try SparseLU(basic: repeated.basic, lp: lp)
        } catch {
            sparseError = error
        }
        // Read again after LU-06.2 (2026-12-22): was `sparseError == .singular(positions: [], rows: [])`,
        // the placeholder of LU-05.1; the lists are filled now and LU-06's tests pin them.
        if case .some(.singular) = sparseError {} else { Issue.record("not .singular: \(String(describing: sparseError))") }
        var denseError: NumericalError?
        do throws(NumericalError) {
            try dense.refactor(basic: repeated.basic, lp: lp)
        } catch {
            denseError = error
        }
        if case .singular(let positions, let rows)? = denseError {
            #expect(positions.count == 1 && rows.count == 1 && (positions[0] == 0 || positions[0] == 1))
        } else {
            Issue.record("the dense factorization: \(String(describing: denseError))")
        }
    }

    /// A basis with an entry that is not finite, or whose elimination overflows, is thrown as
    /// singular (the author's report: "not run"): no trap and no factors with a NaN in them.
    /// An infinite entry makes the floor infinite; a NaN is never a pivot and spoils what it
    /// is subtracted from; 1e308 · [[1, 1], [1, −1]], which is as well conditioned as a
    /// matrix can be, overflows in its one update.
    @Test func aBasisThatIsNotFiniteIsThrownAsSingular() {
        let cases: [(String, [[G5Entry]])] = [
            ("an infinite entry", [[(row: 0, value: .infinity), (row: 1, value: 1)], [(row: 0, value: 1), (row: 1, value: 1)]]),
            ("a NaN entry", [[(row: 0, value: .nan), (row: 1, value: 1)], [(row: 0, value: 1), (row: 1, value: 1)]]),
            ("a NaN alone in its column", [[(row: 0, value: .nan)], [(row: 1, value: 1)]]),
            ("an update that overflows", [[(row: 0, value: 1e308), (row: 1, value: 1e308)], [(row: 0, value: 1e308), (row: 1, value: -1e308)]]),
        ]
        for (label, columns) in cases {
            let g = G5Basis(m: 2, n: 2, columns: columns, basic: [0, 1])
            var thrown: NumericalError?
            do throws(NumericalError) {
                _ = try SparseLU(basic: g.basic, lp: g.lp())
            } catch {
                thrown = error
            }
            // Read again after LU-06.2 (2026-12-22): was `thrown == .singular(positions: [], rows: [])`.
            if case .some(.singular) = thrown {} else { Issue.record("\(label): \(String(describing: thrown))") }
        }
    }

    // MARK: Point 1, scaling: the solves hold no number of their own

    /// The factors of an LP-like basis scaled by hand to those of R·B·C, R and C powers of
    /// two from 2^−40 to 2^40 (pivot value r·u·c, U entry r·v·c, multiplier l·r_k / r_i): the
    /// solves of the scaled factors are the scaled solves bit for bit, `ftran(g·R·b)` is
    /// g·C⁻¹·x and `btran(g·C·c)` is g·R⁻¹·w, with g = 2^−70. So neither solve holds an
    /// absolute number: no floor under a result, a pivot, an entry or a right-hand side (what
    /// the step reviews killed one loop at a time, here for the four loops at once). Whether
    /// `init` finds the same pivot order for R·B·C is another matter: it does when no tie in
    /// the search is decided by a magnitude (measured: 36 of 200 for columns by 2^±3), and
    /// then its results are these.
    @Test func scaledFactorsGiveExactlyScaledSolves() {
        var solves = 0
        for (m, seeds) in [(40, 4), (90, 3)] {
            for seed in 0..<seeds {
                let g = g5LPLike(m: m, seed: UInt64(300_000 + m * 131 + seed), decades: 4)
                guard let lu = try? SparseLU(basic: g.basic, lp: g.lp()) else {
                    Issue.record("m=\(m) seed=\(seed): the initializer threw")
                    continue
                }
                var rng = G5Random(UInt64(310_000 + m * 17 + seed))
                func power(_ rng: inout G5Random) -> Double {
                    Double(sign: .plus, exponent: rng.below(81) - 40, significand: 1)
                }
                let r: [Double] = (0..<m).map { _ in power(&rng) }
                let c: [Double] = (0..<m).map { _ in power(&rng) }
                let global = Double(sign: .plus, exponent: -70, significand: 1)
                var workspace = SparseLU.Workspace(m: m)
                for (t, pivot) in lu.pivots.enumerated() {
                    let ri = r[Int(pivot.row)]
                    workspace.pivots.append(
                        .init(row: pivot.row, position: pivot.position, value: (ri * pivot.value) * c[Int(pivot.position)]))
                    var multipliers: [Double] = []
                    for (k, l) in zip(lu.etas[t].rows, lu.etas[t].multipliers) { multipliers.append(l * (r[Int(k)] / ri)) }
                    workspace.lEtas.append(.init(pivotRow: lu.etas[t].pivotRow, rows: lu.etas[t].rows, multipliers: multipliers))
                    var row: [SparseLU.Workspace.Entry] = []
                    for entry in lu.uRows[t] {
                        row.append(.init(position: entry.position, value: (ri * entry.value) * c[Int(entry.position)]))
                    }
                    workspace.uRows.append(row)
                }
                let scaled = SparseLU(factors: workspace)
                for decades in [4.0, 0.0] {
                    let b = g5RightHandSide(m, &rng, decades: decades)
                    var x = b
                    lu.ftran(&x)
                    var xScaled: [Double] = (0..<m).map { global * r[$0] * b[$0] }
                    scaled.ftran(&xScaled)
                    let expectedX: [Double] = (0..<m).map { global * x[$0] / c[$0] }
                    #expect(g5SameBits(xScaled, expectedX), "m=\(m) seed=\(seed): ftran of the scaled factors is not the scaled ftran")
                    var w = b
                    lu.btran(&w)
                    var wScaled: [Double] = (0..<m).map { global * c[$0] * b[$0] }
                    scaled.btran(&wScaled)
                    let expectedW: [Double] = (0..<m).map { global * w[$0] / r[$0] }
                    #expect(g5SameBits(wScaled, expectedW), "m=\(m) seed=\(seed): btran of the scaled factors is not the scaled btran")
                    #expect(g5Largest(x) > 0 && g5Largest(w) > 0 && x.allSatisfy(\.isFinite) && w.allSatisfy(\.isFinite))
                    solves += 4
                }
            }
        }
        #expect(solves == 7 * 2 * 4)
    }

    // MARK: Point 7: the solves as the design writes them

    /// Both solves are the loops of §5.3 on the stored factors, bit for bit: every sum a
    /// running subtraction in the order of storage, every division a division, nothing
    /// passed over, nothing fused. On LP-like bases with a nucleus (so with fill and U rows
    /// of several entries), for dense right-hand sides, unit vectors and vectors of zeros of
    /// both signs (where passing over a zero shows). Six mutants passed the whole suite, the
    /// step reviews' tests included, and are killed here: in the back substitution of `ftran`
    /// the sum over a U row in reverse order, the sum collected and subtracted once, a
    /// reciprocal for the division, a fused multiply-add, a term passed over when its x is
    /// zero; in the second loop of `btran` a term passed over when its w is zero.
    @Test func theSolvesAreTheLoopsOfTheDesignInStorageOrderBitForBit() {
        var solves = 0
        var longRows = 0
        for (m, seeds) in [(40, 5), (90, 4)] {
            for seed in 0..<seeds {
                let g = g5LPLike(m: m, seed: UInt64(200_000 + m * 131 + seed), decades: 4)
                guard let lu = try? SparseLU(basic: g.basic, lp: g.lp()) else {
                    Issue.record("m=\(m) seed=\(seed): the initializer threw")
                    continue
                }
                longRows += lu.uRows.filter { $0.count >= 3 }.count
                var rng = G5Random(UInt64(210_000 + m * 17 + seed))
                var vectors: [[Double]] = [g5RightHandSide(m, &rng, decades: 4), g5RightHandSide(m, &rng, decades: 0)]
                for _ in 0..<2 {
                    var e = [Double](repeating: 0, count: m)
                    e[rng.below(m)] = 1
                    vectors.append(e)
                }
                vectors.append([Double](repeating: -0.0, count: m))
                vectors.append((0..<m).map { $0 % 2 == 0 ? 0.0 : -0.0 })
                vectors.append((0..<m).map { $0 % 3 == 0 ? -0.0 : ($0 % 3 == 1 ? 0.0 : 1.5) })
                for (index, v) in vectors.enumerated() {
                    var x = v
                    lu.ftran(&x)
                    #expect(g5SameBits(x, g5ReferenceFtran(lu, v)), "m=\(m) seed=\(seed) vector \(index): ftran is not the loop of §5.3")
                    var w = v
                    lu.btran(&w)
                    #expect(g5SameBits(w, g5ReferenceBtran(lu, v)), "m=\(m) seed=\(seed) vector \(index): btran is not the loop of §5.3")
                    solves += 2
                }
            }
        }
        #expect(solves == 9 * 7 * 2)
        #expect(longRows > 100, "\(longRows) U rows of three entries or more")
    }

    // MARK: Point 3: what a repair of the false "singular" has to keep

    /// 24 LP-like cores (order 10 to 40, entries of order 1) with rows, columns or both
    /// scaled by 10^k (the nearest power of two; k in [−s, s], s = 0, 2, 4, 6, 8; for both,
    /// half of s on each side). Three things that hold on the tree as it is and that the
    /// rule recommended in `report.md` keeps (measured there on 200 cores): up to s = 4
    /// nothing healthy is thrown; whatever is accepted, at any s, is solved to a
    /// componentwise backward error below 1e-9; and a basis that is singular exactly (a
    /// column that is another, or twice another) is thrown at every scaling. What is thrown
    /// at s = 6 and 8 is step 1's finding and is only counted here.
    @Test func noScalingMakesASingularBasisPassAndWhatPassesSolves() {
        var cores: [G5Basis] = []
        for m in [10, 20, 40] {
            for seed in 0..<8 { cores.append(g5LPLike(m: m, seed: UInt64(500_000 + m * 131 + seed), decades: 0)) }
        }
        var singularCases = 0
        var thrownAbove: [String: Int] = [:]
        for mode in ["columns", "rows", "both"] {
            for s in [0.0, 2, 4, 6, 8] {
                var thrown = 0
                for (index, core) in cores.enumerated() {
                    var rng = G5Random(UInt64(510_000 + index))
                    let m = core.m
                    let rowDirection: [Double] = (0..<m).map { _ in 2 * rng.unit() - 1 }
                    let columnDirection: [Double] = (0..<(core.n + 1)).map { _ in 2 * rng.unit() - 1 }
                    let rowSpread: Double = mode == "columns" ? 0 : (mode == "both" ? s / 2 : s)
                    let columnSpread: Double = mode == "rows" ? 0 : (mode == "both" ? s / 2 : s)
                    func factor(_ k: Double) -> Double {
                        Double(sign: .plus, exponent: Int((k * 3.321928094887362).rounded()), significand: 1)
                    }
                    func scaled(_ g: G5Basis) -> G5Basis {
                        let r: [Double] = (0..<m).map { factor(rowSpread * rowDirection[$0]) }
                        let c: [Double] = (0..<g.n).map { factor(columnSpread * columnDirection[$0]) }
                        return g.scaled(rows: r, columns: c)
                    }
                    let b = g5RightHandSide(m, &rng, decades: 0)
                    let g = scaled(core)
                    if let lu = try? SparseLU(basic: g.basic, lp: g.lp()) {
                        var x = b
                        lu.ftran(&x)
                        var w = b
                        lu.btran(&w)
                        let columns = g.basisColumns()
                        let omega = max(g5BackwardError(columns, x: x, rhs: b), g5BackwardErrorTransposed(columns, w: w, rhs: b))
                        #expect(omega <= 1e-9, "\(mode) s=\(s) core \(index): accepted with backward error \(omega)")
                    } else {
                        thrown += 1
                        #expect(s > 4, "\(mode) s=\(s) core \(index): a healthy basis is thrown")
                    }
                    if let bad = g5MadeSingular(core, twice: index % 2 == 1, &rng) {
                        let gs = scaled(bad)
                        singularCases += 1
                        #expect(throws: NumericalError.self, "\(mode) s=\(s) core \(index): a singular basis passes") {
                            _ = try SparseLU(basic: gs.basic, lp: gs.lp())
                        }
                    }
                }
                if s > 4 { thrownAbove["\(mode) s=\(Int(s))"] = thrown }
            }
        }
        #expect(singularCases > 300, "\(singularCases) singular cases")
        print("REVIEW scaling: \(cores.count) cores; healthy bases thrown (step 1's finding): \(thrownAbove.sorted { $0.key < $1.key })")
    }

    // MARK: Point 4: the cost of `ftran`

    /// §5.7: a solve costs O(nonzeros of the factors + m). The step review of `btran` has
    /// this for `btran`; the same for `ftran`: a bidiagonal basis of 16 times the order takes
    /// about 16 times the thread's CPU time, best of five (a cost of m² would take 256
    /// times). A unit vector costs what a dense right-hand side costs, by reading: neither
    /// loop looks at a value (measured in release: `report.md`, point 4).
    @Test func theCostOfFtranGrowsWithTheFactorsAndNotWithTheSquareOfTheOrder() {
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
                for _ in 0..<repeats { lu.ftran(&y) }
                best = min(best, Double(clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID) - start) / Double(repeats) * 1e-9)
            }
            return best
        }
        let small = seconds(1_000, repeats: 8)
        let large = seconds(16_000, repeats: 1)
        #expect(large / small < 80, "16 times the order takes \(large / small) times the CPU time")
        print("REVIEW cost of ftran: \(small) s, \(large) s, ratio \(large / small)")
        #endif
    }
}
