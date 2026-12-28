// Diagnostic of the pass REP-CUTS (not delivered): the generator of the closing review of CUT-06, and a dump of
// every candidate row: its cut, or its refusal with the numbers before the pay of the free columns.
import Foundation
import Testing
import ZTronLPNumerics
import ZTronLPSimplex
import ZTronLPTestSupport
@testable import ZTronLPCore
@testable import ZTronLPBranchAndBound

struct C6RNG {
    var a: UInt64
    var b: UInt64
    init(seed: UInt64) { a = seed &* 0x2545F4914F6CDD1D &+ 1; b = seed ^ 0xDEADBEEFCAFEF00D }
    mutating func next() -> UInt64 {
        // xoroshiro128+
        let (s0, s1x) = (a, b)
        let result = s0 &+ s1x
        let s1 = s1x ^ s0
        a = ((s0 << 24) | (s0 >> 40)) ^ s1 ^ (s1 << 16)
        b = (s1 << 37) | (s1 >> 27)
        return result
    }
    mutating func int(_ lo: Int, _ hi: Int) -> Int { lo + Int((next() >> 11) % UInt64(hi - lo + 1)) }
    mutating func unit() -> Double { Double(next() >> 11) * 0x1p-53 }
    mutating func chance(_ p: Double) -> Bool { unit() < p }
    mutating func pick<T>(_ v: [T]) -> T { v[int(0, v.count - 1)] }
    mutating func shuffled(_ n: Int) -> [Int] {
        var v = Array(0..<n)
        for i in stride(from: n - 1, to: 0, by: -1) { v.swapAt(i, int(0, i)) }
        return v
    }
}

private let env6 = ProcessInfo.processInfo.environment
private func hx(_ d: Double) -> String { "\"" + String(d.bitPattern, radix: 16) + "\"" }
private func hl(_ v: [Double]) -> String { "[" + v.map(hx).joined(separator: ",") + "]" }

struct C6Problem {
    var lp: CompiledLP
    var rows: [[Double]]
    var isInt: [Bool]
    var z: [Double]
    var shape: Int
    var free: [Int]
    var explicit: [Int]? = nil
}

/// Shape 9: free columns defined by rows of their own from a one-sided column j, and a row 0
/// in which the entry of j cancels what the free columns bring: the tableau row of the integer
/// column has (nearly) nothing on j, so that the cut must be flat along the ray of j.
func c6Cancel(_ g: inout C6RNG) -> C6Problem {
    let f = g.int(1, 2)
    let extraCols = g.int(0, 2), extraRows = g.int(0, 2)
    let n = 2 + f + extraCols, m = 1 + f + extraRows
    let perm = g.shuffled(n)
    let colB = perm[0], colJ = perm[1]
    let colK = (0..<f).map { perm[2 + $0] }
    let others = (0..<extraCols).map { perm[2 + f + $0] }
    var isInt = [Bool](repeating: false, count: n)
    var xl = [Double](repeating: 0, count: n), xu = [Double](repeating: 0, count: n)
    var z = [Double](repeating: 0, count: n)
    isInt[colB] = true
    z[colB] = Double(g.int(-3, 6))
    switch g.int(0, 4) {
    case 0: (xl[colB], xu[colB]) = (-.infinity, .infinity)
    case 1: (xl[colB], xu[colB]) = (z[colB] - 3, .infinity)
    default: (xl[colB], xu[colB]) = (z[colB] - Double(g.int(1, 5)), z[colB] + Double(g.int(1, 5)))
    }
    isInt[colJ] = g.chance(0.4)
    switch g.int(0, 5) {
    case 0, 1: (xl[colJ], xu[colJ]) = (0, .infinity)
    case 2: (xl[colJ], xu[colJ]) = (-.infinity, 0)
    case 3: (xl[colJ], xu[colJ]) = (0, g.pick([1e9, 1e12, 1e15]))
    case 4: (xl[colJ], xu[colJ]) = (g.pick([-1e9, -1e12, -3, 2]), .infinity)
    default: (xl[colJ], xu[colJ]) = (-.infinity, g.pick([5, 1e10, -7]))
    }
    z[colJ] = xl[colJ].isFinite ? xl[colJ] : xu[colJ]
    for k in colK {
        isInt[k] = g.chance(0.2)
        (xl[k], xu[k]) = (-.infinity, .infinity)
    }
    for o in others {
        isInt[o] = g.chance(0.5)
        z[o] = isInt[o] ? Double(g.int(-2, 5)) : Double(g.int(-8, 16)) / 4
        switch g.int(0, 4) {
        case 0: (xl[o], xu[o]) = (z[o], .infinity)
        case 1: (xl[o], xu[o]) = (-.infinity, z[o])
        case 2: (xl[o], xu[o]) = (z[o] - 1e9, z[o] + 2)
        default: (xl[o], xu[o]) = (z[o] - Double(g.int(0, 3)), z[o] + Double(g.int(0, 3)))
        }
    }
    var rows = [[Double]](repeating: [Double](repeating: 0, count: n), count: m)
    let e0: Double = g.pick([1, 1, 1, 2, -1, 0.5])
    rows[0][colB] = e0
    var w = 0.0
    for (t, k) in colK.enumerated() {
        let a: Double = g.pick([0.1, 0.3, 1.0 / 3, 3, 0.7, 5, 1e-3, 7e5, -0.1, -1.0 / 7, 1, 0.75, 1e-9])
        let p: Double = g.pick([1, 2, 0.5, -1, -4, 1, 3, 0.1])
        let v: Double = g.pick([1, 2, 4, 0.5, 8, -2, 3, 1e6, 0.3])
        rows[0][k] = a
        rows[1 + t][k] = p
        rows[1 + t][colJ] = -v
        w -= a * v / p
        // A chain: the second free column's row holds the first as well, now and then.
        if t == 1 && g.chance(0.4) {
            let q: Double = g.pick([1, -2, 0.5, 0.1])
            rows[2][colK[0]] = q
            // x_k1 = (v1 / p1)·x_j, so row 2 gives x_k2 = (v2 − q·v1/p1)/p2 · x_j.
            let v1p1 = -rows[1][colJ] / rows[1][colK[0]]
            w += a * v / p
            w -= a * (v - q * v1p1) / p
        }
    }
    if g.chance(0.85) { rows[0][colJ] = w } else { rows[0][colJ] = w * (1 + g.pick([1e-12, -1e-9, 0x1p-50])) }
    for o in others {
        for i in 0..<(1 + f) where g.chance(0.6) { rows[i][o] = Double(g.pick([-3, -1, 1, 2, 5])) * g.pick([1, 0.1, 0.25, 1.0 / 3]) }
    }
    for i in (1 + f)..<m {
        for j in 0..<n where g.chance(0.6) { rows[i][j] = Double(g.pick([-3, -2, -1, 1, 2, 4])) * g.pick([1, 0.1, 0.5, 1.0 / 3]) }
        if rows[i].allSatisfy({ $0 == 0 }) { rows[i][colB] = 1 }
    }
    // The free columns at the reference point follow from their rows; row 0 gets a fraction.
    for (t, k) in colK.enumerated() {
        var rest = 0.0
        for j in 0..<n where j != k { rest += rows[1 + t][j] * z[j] }
        z[k] = -rest / rows[1 + t][k]
    }
    var rl: [Double] = [], ru: [Double] = []
    for i in 0..<m {
        var act = 0.0
        for j in 0..<n { act += rows[i][j] * z[j] }
        let frac: Double = i == 0 ? g.pick([0.5, 0.25, 0.3, 0.75, 1.0 / 3, 0.9]) * e0 : 0
        let slackOffs: [Double] = [0, 0.5, 1, 3]
        switch i < 1 + f ? g.pick([0, 0, 0, 1, 2, 3]) : g.pick([0, 1, 2, 3, 2, 3]) {
        case 0: rl.append(act + frac); ru.append(act + frac)
        case 1: rl.append(act + frac - g.pick(slackOffs)); ru.append(act + frac)
        case 2: rl.append(-.infinity); ru.append(act + frac)
        default: rl.append(act + frac); ru.append(.infinity)
        }
    }
    let c = (0..<n).map { _ in Double(g.int(-3, 3)) }
    let lp = denseMIP(c: c, rows: rows, rl: rl, ru: ru, xl: xl, xu: xu, integer: (0..<n).filter { isInt[$0] })
    let basic = ([colB] + colK + ((1 + f)..<m).map { n + $0 }).sorted()
    return C6Problem(lp: lp, rows: rows, isInt: isInt, z: z, shape: 9, free: colK.sorted(), explicit: basic)
}

/// Shapes: 0 chain of free columns, 1 cycle of free columns, 2 an integer free column,
/// 3 free columns whose rows have one side only, 4 tiny and huge entries, 5 bounds of 1e9 to
/// 1e15, 6 free columns sharing every row, 7 rows that nearly cancel, 8 plain.
func c6Problem(_ g: inout C6RNG) -> C6Problem {
    let n = g.int(2, 7), m = g.int(1, 5)
    let shape = g.int(0, 8)
    var isInt = (0..<n).map { _ in g.chance(0.5) }
    var kind = (0..<n).map { _ in g.pick([0, 0, 0, 0, 1, 1, 2, 2, 3, 4]) }
    var free: [Int] = []
    if shape <= 3 || shape == 6 || g.chance(0.3) {
        let f = min(n - 1, g.int(1, 3))
        free = Array(g.shuffled(n)[0..<f])
        for j in free { kind[j] = 3 }
        if shape == 2 { isInt[free[0]] = true } else { for j in free { isInt[j] = g.chance(0.25) } }
    }
    free = (0..<n).filter { kind[$0] == 3 }
    if !isInt.contains(true) { isInt[g.int(0, n - 1)] = true }
    var z = [Double](repeating: 0, count: n)
    var xl = z, xu = z
    let big = shape == 5 || g.chance(0.15)
    for j in 0..<n {
        z[j] = isInt[j] ? Double(g.int(-4, 9)) : g.pick([Double(g.int(-20, 40)) / 4, Double(g.int(-9, 20)) / 3, Double(g.int(-30, 60)) / 10])
        var below = isInt[j] ? Double(g.int(0, 6)) : Double(g.int(0, 24)) / 4
        var above = isInt[j] ? Double(g.int(0, 6)) : Double(g.int(0, 24)) / 4
        if big && g.chance(0.6) {
            let b: Double = g.pick([1e9, 1e10, 1e12, 1e15, 4.5e13, 7e9, 0x1p40])
            switch g.int(0, 2) {
            case 0: below = b
            case 1: above = b
            default: (below, above) = (b, b)
            }
        }
        (xl[j], xu[j]) = (z[j] - below, z[j] + above)
        if isInt[j] { (xl[j], xu[j]) = (xl[j].rounded(.down), xu[j].rounded(.up)) }
        switch kind[j] {
        case 1: xu[j] = .infinity
        case 2: xl[j] = -.infinity
        case 3: (xl[j], xu[j]) = (-.infinity, .infinity)
        case 4: xu[j] = xl[j]
        default: break
        }
    }
    func entry(_ g: inout C6RNG) -> Double {
        var v: Double
        switch g.int(0, 11) {
        case 0...4: v = Double(g.pick([-5, -3, -2, -1, 1, 1, 2, 3, 4, 6]))
        case 5, 6: v = Double(g.pick([-7, -3, -1, 1, 3, 5, 9])) / Double(g.pick([2, 4, 8, 16]))
        case 7, 8: v = 0.1 * Double(g.pick([-17, -7, -3, -1, 1, 3, 7, 13]))
        case 9: v = Double(g.pick([-7, -4, -2, -1, 1, 2, 5, 8])) / 3
        default: v = Double(g.pick([-11, -5, -1, 1, 6, 13])) / 7
        }
        if shape == 4 || g.chance(0.06) {
            switch g.int(0, 4) {
            case 0: v *= g.pick([1e-7, 1e-9, 1e-12, 3e-6, 0x1p-30])
            case 1: v *= g.pick([1e6, 1e8, 1e10, 7e5, 0x1p33])
            case 2: v *= g.pick([1e-3, 1e3])
            default: break
            }
        }
        return v
    }
    var rows: [[Double]] = []
    var rl: [Double] = [], ru: [Double] = []
    for i in 0..<m {
        var row = [Double](repeating: 0, count: n)
        if shape == 7 && i > 0 && g.chance(0.6) {
            row = rows[i - 1]
            let j = g.int(0, n - 1)
            row[j] = row[j] * (1 + g.pick([1e-9, -1e-12, 1e-6, 0x1p-40])) + g.pick([0, 0, 1e-8, 1])
        } else {
            let density = g.pick([0.35, 0.55, 0.8])
            for j in 0..<n where g.chance(density) { row[j] = entry(&g) }
            if !free.isEmpty {
                let f = free.count
                switch shape {
                case 0:     // chain: row i holds free i and i + 1
                    for j in free { row[j] = 0 }
                    row[free[i % f]] = entry(&g)
                    if (i % f) + 1 < f { row[free[(i % f) + 1]] = entry(&g) }
                case 1:     // cycle
                    for j in free { row[j] = 0 }
                    row[free[i % f]] = entry(&g)
                    row[free[(i + 1) % f]] = entry(&g)
                case 6:     // every row holds every free column
                    for j in free { row[j] = entry(&g) }
                default:
                    if g.chance(0.7) { row[g.pick(free)] = entry(&g) }
                }
            }
            if row.allSatisfy({ $0 == 0 }) { row[g.int(0, n - 1)] = 1 }
        }
        var act = 0.0
        for j in 0..<n { act += row[j] * z[j] }
        let offs: [Double] = [0, 0, 0.5, 0.25, 1, 2, 0.1, 1.0 / 3, 3.75, 0.01, 6]
        let touchesFree = free.contains { row[$0] != 0 }
        var rowKind = g.pick([0, 0, 0, 1, 2, 2, 3, 3, 4])   // 0 equality, 1 range, 2 ≤, 3 ≥, 4 free
        if shape == 3 && touchesFree { rowKind = g.pick([2, 3]) }
        if rowKind == 4 && !g.chance(0.4) { rowKind = 0 }
        switch rowKind {
        case 0: rl.append(act); ru.append(act)
        case 1: rl.append(act - g.pick(offs)); ru.append(act + g.pick(offs))
        case 2: rl.append(-.infinity); ru.append(act + g.pick(offs))
        case 3: rl.append(act - g.pick(offs)); ru.append(.infinity)
        default: rl.append(-.infinity); ru.append(.infinity)
        }
        rows.append(row)
    }
    let c = (0..<n).map { _ in Double(g.int(-4, 4)) }
    let lp = denseMIP(c: c, rows: rows, rl: rl, ru: ru, xl: xl, xu: xu, integer: (0..<n).filter { isInt[$0] })
    return C6Problem(lp: lp, rows: rows, isInt: isInt, z: z, shape: shape, free: free)
}

private func c6Status(lower: Double, upper: Double, _ g: inout C6RNG) -> (BasisStatus, Double) {
    if lower == upper && lower.isFinite { return (.fixed, lower) }
    if lower.isFinite && upper.isFinite { return g.chance(0.5) ? (.atLower, lower) : (.atUpper, upper) }
    if lower.isFinite { return (.atLower, lower) }
    if upper.isFinite { return (.atUpper, upper) }
    return (.free, 0)
}

/// Every basic column that is flagged integer: the row, the cut or the refusal, and for a refusal of the cut the
/// numbers of the substitution before the pay.
private func c6Cuts(tableau: Tableau, lp: CompiledLP, basis: Basis, x: [Double], bounds: GomoryCuts.Bounds?, flags: [Bool]) -> String {
    var out: [String] = []
    let b = bounds ?? GomoryCuts.bounds(of: lp)
    let activity = lp.rowActivity(x)
    for j in 0..<(lp.n + lp.m) where basis.status[j] == .basic && flags[j] {
        let row = tableau.row(ofBasicColumn: j)
        let value = j < lp.n ? x[j] : activity[j - lp.n]
        let candidate = GomoryCuts.gomoryFraction(value) != nil
        let shifted = GomoryCuts.gomoryRow(row, lp: lp, basis: basis, x: x, bounds: b, integer: flags)
        guard case .success(let gomory) = shifted else {
            if case .failure(let refusal) = shifted {
                out.append("{\"col\":\(j),\"cand\":\(candidate),\"row\":\"\(refusal)\",\"refusal\":\"\(refusal)\"}")
            }
            continue
        }
        var fin: String
        let result = GomoryCuts.gomoryCut(fromRow: row, lp: lp, basis: basis, x: x, bounds: bounds, minEfficacy: -.infinity)
        switch result {
        case .failure(let refusal):
            var substitution = GomoryCuts.Substitution(structuralColumns: lp.n)
            substitution.substituteStructurals(of: gomory)
            substitution.substituteLogicals(of: gomory, lp: lp)
            let ofTheCut: [String] = gomory.terms.filter { Int($0.column) >= lp.n }.map { String(Int($0.column) - lp.n) }
            let columnsPart: String = "\"c\":" + hl(substitution.coefficient) + ",\"e\":" + hl(substitution.coefficientError)
            let constantPart: String = ",\"C\":" + hx(substitution.constant) + ",\"EC\":" + hx(substitution.constantError)
            let rest: String = ",\"relax\":" + hx(gomory.relaxation) + ",\"rows\":[" + ofTheCut.joined(separator: ",") + "]"
            fin = "\"refusal\":\"\(refusal)\",\"raw\":{" + columnsPart + constantPart + rest + "}"
        case .success(let cut):
            fin = "\"cols\":[\(cut.columns.map { String($0) }.joined(separator: ","))],\"coef\":\(hl(cut.coefficients)),\"lower\":\(hx(cut.lower)),\"viol\":\(hx(cut.violation(at: x)))"
        }
        out.append("{\"col\":\(j),\"cand\":\(candidate),\"row\":\"ok\",\(fin)}")
    }
    return "[" + out.joined(separator: ",") + "]"
}

@Suite struct ZZCutsFamily {
    @Test func dump() async throws {
        let env = ProcessInfo.processInfo.environment
        let path = env["C6_PATH"] ?? "/private/tmp/claude-501/s/523035753280/scratchpad/run/rep-cuts/authors/scratch/dump-default.jsonl"
        FileManager.default.createFile(atPath: path, contents: nil)
        let handle = try #require(FileHandle(forWritingAtPath: path))
        defer { try? handle.close() }
        let count = Int(env["C6_COUNT"] ?? "") ?? 2000
        let seed = UInt64(env["C6_SEED"] ?? "") ?? 606
        var g = C6RNG(seed: seed)
        var (problems, cases) = (0, 0)
        for id in 0..<count {
            let p = g.chance(0.3) ? c6Cancel(&g) : c6Problem(&g)
            let lp = p.lp
            let (n, m) = (lp.n, lp.m)
            let flags = GomoryCuts.integerFlags(of: lp)
            var dumped: [String] = []
            /// One case: a basis, a point, the bounds handed in (nil: the problem's own), a tableau.
            func add(_ kind: String, _ off: Double, _ basis: Basis, _ x: [Double], _ tableau: Tableau, _ node: (lower: [Double], upper: [Double])?) {
                let bounds = node.map { GomoryCuts.bounds(of: lp, lower: $0.lower, upper: $0.upper) }
                let text = c6Cuts(tableau: tableau, lp: lp, basis: basis, x: x, bounds: bounds, flags: flags)
                let (bl, bu) = (node?.lower ?? lp.xl, node?.upper ?? lp.xu)
                let full = bounds ?? GomoryCuts.bounds(of: lp)
                dumped.append("{\"lb\":\(hl(Array(full.lower[n...]))),\"ub\":\(hl(Array(full.upper[n...]))),\"kind\":\"\(kind)\",\"off\":\(off),\"status\":[\(basis.status.map { String($0.rawValue) }.joined(separator: ","))],\"x\":\(hl(x)),\"bl\":\(hl(bl)),\"bu\":\(hl(bu)),\"cuts\":\(text)}")
                cases += 1
            }
            func offTableau(_ basis: Basis, _ x: [Double], delta: Double, _ g: inout C6RNG) -> Tableau? {
                let moved = p.rows.map { row in row.map { v in v == 0 ? 0 : v * (1 + delta * (2 * g.unit() - 1)) } }
                let other = denseMIP(c: lp.c, rows: moved, rl: lp.rl, ru: lp.ru, xl: lp.xl, xu: lp.xu, integer: lp.integerColumns.map { Int($0) })
                guard other.nnz == lp.nnz else { return nil }
                let basic = (0..<(n + m)).filter { basis.status[$0] == .basic }.map { Int32($0) }
                guard basic.count == m else { return nil }
                var factorization = Simplex().makeFactorization(rows: m)
                do { try factorization.refactor(basic: basic, lp: other) } catch { return nil }
                return try? Tableau(lp: lp, basis: basis, x: x, scaled: Scaler.scale(lp, mode: .none), factorization: factorization)
            }
            var bases: [(kind: String, basis: Basis, x: [Double])] = []
            // (a) the product's optimum, for the problem's objective and for another.
            for round in 0..<2 {
                var model = lp
                if round == 1 {
                    let c = (0..<n).map { _ in Double(g.int(-3, 3)) }
                    model = denseMIP(c: c, rows: p.rows, rl: lp.rl, ru: lp.ru, xl: lp.xl, xu: lp.xu, integer: lp.integerColumns.map { Int($0) })
                }
                if let analysis = try? await Simplex(presolve: false).solve(model), analysis.status == .optimal, let primal = analysis.primal {
                    bases.append(("simplex", analysis.basis, primal))
                }
            }
            // (b) random bases; a free structural column is basic where it can be.
            for attempt in 0..<4 {
                var order = g.shuffled(n + m)
                let freeFirst = order.filter { $0 < n && lp.xl[$0] == -.infinity && lp.xu[$0] == .infinity }
                if g.chance(0.8) { order = freeFirst + order.filter { !freeFirst.contains($0) } }
                var basic = Array(order[0..<m]).sorted()
                if attempt == 3 {
                    guard let explicit = p.explicit else { continue }
                    basic = explicit
                }
                var status = [BasisStatus](repeating: .atLower, count: n + m)
                var value = [Double](repeating: 0, count: n + m)
                for c in 0..<(n + m) {
                    if basic.contains(c) { status[c] = .basic; continue }
                    (status[c], value[c]) = c6Status(lower: c < n ? lp.xl[c] : lp.rl[c - n], upper: c < n ? lp.xu[c] : lp.ru[c - n], &g)
                }
                let basis = Basis(status: status, basic: basic.map { Int32($0) })
                guard let probe = try? Tableau(lp: lp, basis: basis, x: [Double](repeating: 0, count: n)) else { continue }
                var rhs = [Double](repeating: 0, count: m)
                for c in 0..<(n + m) where status[c] != .basic && value[c] != 0 {
                    if c < n { for i in 0..<m { rhs[i] -= p.rows[i][c] * value[c] } } else { rhs[c - n] += value[c] }
                }
                probe.ftran(&rhs)
                var x = Array(value[0..<n])
                for (k, c) in basic.enumerated() where c < n { x[c] = rhs[k] }
                guard x.allSatisfy(\.isFinite) else { continue }
                bases.append(("random", basis, x))
            }
            for (kind, basis, x) in bases {
                guard (0..<(n + m)).filter({ basis.status[$0] == .basic }).count == m else { continue }
                if let own = try? Tableau(lp: lp, basis: basis, x: x) { add(kind, 0, basis, x, own, nil) }
                let delta: Double = g.pick([1e-13, 1e-9, 1e-5, 1e-2])
                if let off = offTableau(basis, x, delta: delta, &g) { add(kind, delta, basis, x, off, nil) }
            }
            // (c) a node: bounds tighter than the problem's, the node's own optimum, the problem's rows.
            for (kind, _, x) in bases where kind == "simplex" {
                var (nl, nu) = (lp.xl, lp.xu)
                var changed = false
                for j in g.shuffled(n).prefix(3) {
                    if p.isInt[j] {
                        if x[j] != x[j].rounded() {
                            if g.chance(0.5) { nu[j] = x[j].rounded(.down) } else { nl[j] = x[j].rounded(.up) }
                            changed = true
                        } else if g.chance(0.5) {
                            if g.chance(0.5) { nl[j] = x[j] - Double(g.int(0, 2)) } else { nu[j] = x[j] + Double(g.int(0, 2)) }
                            changed = true
                        }
                    } else if g.chance(0.6) {
                        // A continuous column, a free one too, gets a bound at the node.
                        if g.chance(0.5) { nl[j] = max(nl[j], x[j] - g.pick([0, 0.5, 2, 1e3])) } else { nu[j] = min(nu[j], x[j] + g.pick([0, 0.5, 2, 1e3])) }
                        changed = true
                    }
                }
                guard changed, (0..<n).allSatisfy({ nl[$0] <= nu[$0] }) else { continue }
                let nodeLP = denseMIP(c: lp.c, rows: p.rows, rl: lp.rl, ru: lp.ru, xl: nl, xu: nu, integer: lp.integerColumns.map { Int($0) })
                guard let analysis = try? await Simplex(presolve: false).solve(nodeLP), analysis.status == .optimal, let primal = analysis.primal else { continue }
                guard let tableau = try? Tableau(lp: lp, basis: analysis.basis, x: primal) else { continue }
                add("node", 0, analysis.basis, primal, tableau, (nl, nu))
                if let off = offTableau(analysis.basis, primal, delta: g.pick([1e-12, 1e-6]), &g) {
                    add("node", 1e-6, analysis.basis, primal, off, (nl, nu))
                }
            }
            let a = "[" + p.rows.map(hl).joined(separator: ",") + "]"
            let line = "{\"id\":\(id),\"n\":\(n),\"m\":\(m),\"shape\":\(p.shape),\"A\":\(a),\"xl\":\(hl(lp.xl)),\"xu\":\(hl(lp.xu)),\"rl\":\(hl(lp.rl)),\"ru\":\(hl(lp.ru)),\"int\":[\(p.isInt.map { $0 ? "1" : "0" }.joined(separator: ","))],\"flags\":[\(flags.map { $0 ? "1" : "0" }.joined(separator: ","))],\"z\":\(hl(p.z)),\"cases\":[\(dumped.joined(separator: ","))]}\n"
            handle.write(line.data(using: .utf8)!)
            problems += 1
        }
        print("C6SCRATCH problems \(problems) cases \(cases)")
    }
    /// What `gomoryCut` costs over the rows of the netlib problems, every structural column taken for an integer one,
    /// and a digest of every cut: the same before and after where nothing moves.
    @Test func netlibTime() async throws {
        let clock = ContinuousClock()
        var digest: UInt64 = 0xcbf2_9ce4_8422_2325
        func mix(_ v: UInt64) { digest = (digest ^ v) &* 0x100_0000_01b3 }
        var (cuts, refused, unbounded, cleaned) = (0, 0, 0, 0)
        var best = [Double](repeating: .infinity, count: 1)
        var work: [(lp: CompiledLP, basis: Basis, x: [Double], bounds: GomoryCuts.Bounds, flags: [Bool], rows: [Tableau.Row])] = []
        for instance in ReferenceValues.netlib {
            let lp = try NetlibFixtures.load(instance.name)
            let analysis = try await Simplex(presolve: false).solve(lp)
            let x = try #require(analysis.primal, "\(instance.name)")
            let tableau = try Tableau(lp: lp, basis: analysis.basis, x: x)
            var flags = GomoryCuts.integerFlags(of: lp)
            for j in 0..<lp.n { flags[j] = true }
            work.append((lp, analysis.basis, x, GomoryCuts.bounds(of: lp), flags,
                tableau.basic.filter { Int($0) < lp.n }.map { tableau.row(ofBasicColumn: Int($0)) }))
        }
        for round in 0..<5 {
            let time = clock.measure {
                for item in work {
                    for row in item.rows {
                        let result = GomoryCuts.gomoryCut(
                            fromRow: row, lp: item.lp, basis: item.basis, x: item.x, bounds: item.bounds, integer: item.flags,
                            minEfficacy: 0)
                        guard round == 0 else { continue }
                        switch result {
                        case .success(let cut):
                            cuts += 1
                            for (c, a) in zip(cut.columns, cut.coefficients) { mix(UInt64(c)); mix(a.bitPattern) }
                            mix(cut.lower.bitPattern)
                        case .failure(let refusal):
                            refused += 1
                            if case .unbounded = refusal { unbounded += 1 }
                            if case .cleaned = refusal { cleaned += 1 }
                        }
                    }
                }
            }
            best[0] = min(best[0], Double(time.components.seconds) + Double(time.components.attoseconds) * 1e-18)
            print("ZZNETLIB round \(round): \(time)")
        }
        print("ZZNETLIB cuts \(cuts) refused \(refused) unbounded \(unbounded) cleaned \(cleaned) digest \(String(digest, radix: 16)) best \(best[0]) s")
    }

    /// One line for each seeded problem of the reviewer's family, solved by the default search with cuts: the status,
    /// the objective, the nodes and the Gomory cuts applied. To be compared before and after.
    @Test func searches() async throws {
        let env = ProcessInfo.processInfo.environment
        guard let path = env["C6_SEARCH"] else { return }
        let count = Int(env["C6_COUNT"] ?? "") ?? 1000
        var g = C6RNG(seed: UInt64(env["C6_SEED"] ?? "") ?? 9000)
        var lines: [String] = []
        for id in 0..<count {
            let p = g.chance(0.3) ? c6Cancel(&g) : c6Problem(&g)
            let lp = p.lp
            var parts: [String] = []
            for cuts in [Cuts(knapsackCover: false), Cuts.none] {
                do {
                    let analysis = try await BranchAndBound(cuts: cuts, nodeLimit: 300).solve(lp)
                    let objective: String = analysis.objectiveValue.map { String($0) } ?? "nil"
                    let applied: Int = analysis.cuts.applied[.gomory, default: 0]
                    let refused: Int = analysis.cuts.gomoryRowsRefused[.unbounded, default: 0]
                    parts.append("\(analysis.status) | \(objective) | \(analysis.nodesProcessed) | \(applied) | \(refused)")
                } catch {
                    parts.append("threw \(error) | | | |")
                }
            }
            lines.append("\(id) | " + parts.joined(separator: " | "))
        }
        try lines.joined(separator: "\n").write(toFile: path, atomically: true, encoding: .utf8)
        print("C6SEARCH \(count) problems")
    }
}
