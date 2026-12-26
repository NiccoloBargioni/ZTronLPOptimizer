// SCRATCH probe of the review of MPR-03.6 (not handed back).
import Testing
import Foundation
import ZTronLPCore
import ZTronLPSimplex
import ZTronLPTestSupport
@testable import ZTronLPBranchAndBound

enum P6Support {
    static let inf = Double.infinity
    /// What `optimum(of:)` found.
    enum Answer: Equatable {
        /// No point: every integer assignment leaves the continuous columns without one.
        case infeasible
        /// A point and the least internal (minimization) objective.
        case optimal(objective: Double, point: [Double])
        /// The best point found lies on the artificial box of a column without a bound: the
        /// model is unbounded (or its optimum is beyond the box).
        case unbounded
        /// Not enumerated: an integer column without finite bounds, or too many assignments.
        case refused
    }

    /// The optimum of a small mixed model, by brute force: every integer assignment of the
    /// integer columns (the integers within 1e-9 of their bounds), and for each the LP over
    /// the continuous columns (at most four) by enumeration of the vertices of its polyhedron,
    /// an infinite column bound replaced by ±`box`. A vertex is a point where `k` of the
    /// constraints hold with equality (k the number of continuous columns), solved by Gauss
    /// with partial pivoting, and kept when it holds every constraint within
    /// 1e-9·max(1, |side|). Nothing of the package is used but the model's data.
    static func optimum(of lp: CompiledLP, box: Double = 1e4, limit: Int = 4096) -> Answer {
        let mask = lp.integerMask()
        let ints = (0..<lp.n).filter { mask[$0] }
        let conts = (0..<lp.n).filter { !mask[$0] }
        guard conts.count <= 4 else { return .refused }
        var dense = [[Double]](repeating: [Double](repeating: 0, count: lp.n), count: lp.m)
        for j in 0..<lp.n {
            for p in lp.a.colStart[j]..<lp.a.colStart[j + 1] { dense[Int(lp.a.rowIndex[p])][j] = lp.a.values[p] }
        }
        var lower: [Int] = []
        var count: [Int] = []
        var size = 1
        for j in ints {
            guard lp.xl[j].isFinite, lp.xu[j].isFinite else { return .refused }
            let low = Int((lp.xl[j] - 1e-9).rounded(.up))
            let high = Int((lp.xu[j] + 1e-9).rounded(.down))
            lower.append(low)
            count.append(Swift.max(0, high - low + 1))
            size *= Swift.max(0, high - low + 1)
            if size > limit { return .refused }
        }
        if size == 0 { return .infeasible }
        let k = conts.count
        // Constraints over the continuous columns: g·y ≥ b (sign +1) or g·y ≤ b (sign −1).
        struct Constraint { var g: [Double]; var b: Double; var sign: Double; var artificial: Int? }
        var columnConstraints: [Constraint] = []
        for (t, j) in conts.enumerated() {
            var g = [Double](repeating: 0, count: k)
            g[t] = 1
            columnConstraints.append(Constraint(g: g, b: lp.xl[j].isFinite ? lp.xl[j] : -box, sign: 1, artificial: lp.xl[j].isFinite ? nil : t))
            columnConstraints.append(Constraint(g: g, b: lp.xu[j].isFinite ? lp.xu[j] : box, sign: -1, artificial: lp.xu[j].isFinite ? nil : t))
        }
        var best: (objective: Double, point: [Double], artificial: Bool)? = nil
        var digit = [Int](repeating: 0, count: ints.count)
        for _ in 0..<size {
            var x = [Double](repeating: 0, count: lp.n)
            for (p, j) in ints.enumerated() { x[j] = Double(lower[p] + digit[p]) }
            var constraints = columnConstraints
            var possible = true
            for i in 0..<lp.m {
                var rest = 0.0
                var magnitude = 0.0
                for j in ints where dense[i][j] != 0 {
                    rest += dense[i][j] * x[j]
                    magnitude += abs(dense[i][j] * x[j])
                }
                let g = conts.map { dense[i][$0] }
                if g.allSatisfy({ $0 == 0 }) {
                    let allowance = 1e-9 * Swift.max(1, magnitude)
                    if lp.rl[i] - rest > allowance || rest - lp.ru[i] > allowance { possible = false }
                    continue
                }
                if lp.rl[i].isFinite { constraints.append(Constraint(g: g, b: lp.rl[i] - rest, sign: 1, artificial: nil)) }
                if lp.ru[i].isFinite { constraints.append(Constraint(g: g, b: lp.ru[i] - rest, sign: -1, artificial: nil)) }
            }
            if possible {
                func holds(_ y: [Double]) -> Bool {
                    for c in constraints {
                        var v = 0.0
                        for t in 0..<k { v += c.g[t] * y[t] }
                        let allowance = 1e-9 * Swift.max(1, abs(c.b))
                        if c.sign > 0 ? (c.b - v > allowance) : (v - c.b > allowance) { return false }
                    }
                    return true
                }
                func consider(_ y: [Double]) {
                    var full = x
                    for (t, j) in conts.enumerated() { full[j] = y[t] }
                    let value = lp.internalObjective(at: full)
                    var artificial = false
                    for c in columnConstraints {
                        if let t = c.artificial, abs(y[t] - c.b) <= 1e-6 * box { artificial = true }
                    }
                    if best == nil || value < best!.objective - 1e-12 { best = (value, full, artificial) }
                }
                if k == 0 {
                    consider([])
                } else {
                    // Subsets of k constraints.
                    var pick = Array(0..<k)
                    let total = constraints.count
                    while true {
                        if let y = solve(pick.map { constraints[$0].g }, pick.map { constraints[$0].b }), holds(y) {
                            consider(y)
                        }
                        // Next subset.
                        var p = k - 1
                        while p >= 0 && pick[p] == total - k + p { p -= 1 }
                        if p < 0 { break }
                        pick[p] += 1
                        for q in (p + 1)..<k { pick[q] = pick[q - 1] + 1 }
                    }
                }
            }
            // Advance the odometer.
            var p = digit.count - 1
            while p >= 0 && digit[p] == count[p] - 1 {
                digit[p] = 0
                p -= 1
            }
            if p >= 0 { digit[p] += 1 }
        }
        guard let best else { return .infeasible }
        if best.artificial { return .unbounded }
        return .optimal(objective: best.objective, point: best.point)
    }

    /// Solves the square system `rows·y = rhs` by Gauss with partial pivoting; `nil` when it
    /// is singular (a pivot below 1e-12 of the largest entry).
    static func solve(_ rows: [[Double]], _ rhs: [Double]) -> [Double]? {
        let k = rhs.count
        var a = rows
        var b = rhs
        let scale = rows.flatMap { $0 }.map(abs).max() ?? 0
        guard scale > 0 else { return nil }
        for col in 0..<k {
            var pivot = col
            for r in col..<k where abs(a[r][col]) > abs(a[pivot][col]) { pivot = r }
            guard abs(a[pivot][col]) > 1e-12 * scale else { return nil }
            a.swapAt(col, pivot)
            b.swapAt(col, pivot)
            for r in (col + 1)..<k {
                let f = a[r][col] / a[col][col]
                if f == 0 { continue }
                for c in col..<k { a[r][c] -= f * a[col][c] }
                b[r] -= f * b[col]
            }
        }
        var y = [Double](repeating: 0, count: k)
        for r in stride(from: k - 1, through: 0, by: -1) {
            var s = b[r]
            for c in (r + 1)..<k { s -= a[r][c] * y[c] }
            y[r] = s / a[r][r]
        }
        return y
    }
}

func p6LP(rows: [[Double]], rl: [Double], ru: [Double], c: [Double], xl: [Double], xu: [Double], integer: [Int32], sense: ObjectiveSense = .minimize) -> CompiledLP {
    var e: [(row: Int, col: Int, value: Double)] = []
    for (i, r) in rows.enumerated() { for (j, v) in r.enumerated() where v != 0 { e.append((i, j, v)) } }
    return CompiledLP(a: SparseCSC.fromTriplets(rows: rows.count, cols: c.count, e), c: c, c0: 0, sense: sense, xl: xl, xu: xu, rl: rl, ru: ru, integerColumns: integer)
}

/// GENERATOR
func p6Model(_ seed: UInt64) -> CompiledLP {
    var g = SeededGenerator(seed: seed &* 6_364_136 &+ 0x5E6)
    let inf = Double.infinity
    // Columns: 2 to 4 integer, 1 to 3 continuous.
    let ni = g.integer(in: 2...4), nc = g.integer(in: 1...3), n = ni + nc
    var xl = [Double](), xu = [Double](), at = [Double]()
    for j in 0..<n {
        let lo = Double(g.integer(in: -2...1)), hi = lo + Double(g.integer(in: 1...4))
        let v = j < ni ? Double(g.integer(in: Int(lo)...Int(hi))) : lo + (hi - lo) * Double(g.integer(in: 0...4)) / 4
        at.append(v)
        xl.append(j >= ni && g.chance(0.15) ? -inf : lo)
        xu.append(j >= ni && g.chance(0.15) ? inf : hi)
    }
    var rows = [[Double]](), rl = [Double](), ru = [Double]()
    func act(_ r: [Double]) -> Double { var s = 0.0; for j in 0..<n { s += r[j] * at[j] }; return s }
    let mags: [Double] = [1, 2, 3, 0.5, 4, 1.5, 0.3, 7]
    func coefficient() -> Double { mags[g.integer(in: 0...(mags.count - 1))] * (g.chance(0.5) ? 1 : -1) }
    // One to three doubleton equations; the kind goes round with the seed.
    for d in 0..<g.integer(in: 1...3) {
        var r = [Double](repeating: 0, count: n)
        switch (Int(seed) + d) % 4 {
        case 0 where nc >= 2:                                  // continuous, continuous
            let a = ni + g.integer(in: 0...(nc - 1)); var b = ni + g.integer(in: 0...(nc - 1)); if a == b { b = ni + (b - ni + 1) % nc }
            r[a] = coefficient(); r[b] = coefficient()
        case 1, 0:                                             // integer, continuous
            r[g.integer(in: 0...(ni - 1))] = coefficient(); r[ni + g.integer(in: 0...(nc - 1))] = coefficient()
        case 2:                                                // integer pair, whole ratio
            let a = g.integer(in: 0...(ni - 1)), b = (a + 1) % ni
            let s = [1.0, 2, 3, 0.1][g.integer(in: 0...3)] * (g.chance(0.5) ? 1 : -1)
            r[a] = s; r[b] = s * Double(g.integer(in: 1...3)) * (g.chance(0.5) ? 1 : -1)
        default:                                               // integer pair, ratio not whole
            let a = g.integer(in: 0...(ni - 1)), b = (a + 1) % ni
            r[a] = 2 * (g.chance(0.5) ? 1 : -1); r[b] = 3 * (g.chance(0.5) ? 1 : -1)
        }
        let v = act(r)
        rows.append(r); rl.append(v); ru.append(v)
    }
    for _ in 0..<g.integer(in: 1...3) {
        var r = [Double](repeating: 0, count: n)
        for j in 0..<n where g.chance(0.6) { r[j] = coefficient() }
        let v = act(r)
        rows.append(r)
        rl.append(g.chance(0.4) ? v - Double(g.integer(in: 0...4)) / 2 : -inf)
        ru.append(v + Double(g.integer(in: 0...4)) / 2)
        if g.chance(0.1) { ru[ru.count - 1] = v - 1; rl[rl.count - 1] = -inf }   // now and then no point there
    }
    let c = (0..<n).map { _ in Double(g.integer(in: -5...5)) }
    return p6LP(rows: rows, rl: rl, ru: ru, c: c, xl: xl, xu: xu, integer: (0..<ni).map { Int32($0) }, sense: seed % 2 == 0 ? .minimize : .maximize)
}
/// END GENERATOR


/// Dense family: every column in several rows, tight boxes, so that P5 and P6 take little.
func p6Dense(_ seed: UInt64) -> CompiledLP {
    var g = SeededGenerator(seed: seed &* 99_991 &+ 0xD5E)
    let ni = g.integer(in: 2...4), nc = g.integer(in: 2...3), n = ni + nc
    var xl = [Double](), xu = [Double](), at = [Double]()
    for j in 0..<n {
        let lo = Double(g.integer(in: -2...1)), hi = lo + Double(g.integer(in: 2...4))
        xl.append(lo); xu.append(hi)
        at.append(j < ni ? Double(g.integer(in: Int(lo)...Int(hi))) : lo + (hi - lo) * Double(g.integer(in: 0...8)) / 8)
    }
    func act(_ r: [Double]) -> Double { var s = 0.0; for j in 0..<n { s += r[j] * at[j] }; return s }
    let mags: [Double] = [1, 2, 3, 0.5, 4, 1.5, 0.3, 7]
    func co() -> Double { mags[g.integer(in: 0...7)] * (g.chance(0.5) ? 1 : -1) }
    var rows = [[Double]](), rl = [Double](), ru = [Double]()
    for d in 0..<g.integer(in: 1...2) {
        var r = [Double](repeating: 0, count: n)
        switch (Int(seed) + d) % 4 {
        case 0: r[ni] = co(); r[ni + 1] = co()
        case 1: r[g.integer(in: 0...(ni - 1))] = co(); r[ni + g.integer(in: 0...(nc - 1))] = co()
        case 2: let s = [1.0, 2, 3, 0.1][g.integer(in: 0...3)] * (g.chance(0.5) ? 1 : -1); r[0] = s; r[1] = s * Double(g.integer(in: 1...3)) * (g.chance(0.5) ? 1 : -1)
        default: r[0] = 2 * (g.chance(0.5) ? 1 : -1); r[1] = 3 * (g.chance(0.5) ? 1 : -1)
        }
        let v = act(r); rows.append(r); rl.append(v); ru.append(v)
    }
    for _ in 0..<g.integer(in: 2...4) {
        var r = [Double](repeating: 0, count: n)
        for j in 0..<n where g.chance(0.8) { r[j] = co() }
        let v = act(r); rows.append(r)
        rl.append(g.chance(0.4) ? v - Double(g.integer(in: 0...4)) / 2 : -.infinity); ru.append(v + Double(g.integer(in: 0...4)) / 2)
    }
    return p6LP(rows: rows, rl: rl, ru: ru, c: (0..<n).map { _ in Double(g.integer(in: -5...5)) }, xl: xl, xu: xu, integer: (0..<ni).map { Int32($0) }, sense: seed % 2 == 0 ? .minimize : .maximize)
}
/// Scaled family: x_j + q·x_k = b with q, b large, x_j in a small box; a third row binds x_k with others.
func p6Scaled(_ seed: UInt64, integerPartner: Bool) -> CompiledLP {
    var g = SeededGenerator(seed: seed &* 31_337 &+ 0x5CA)
    let q = [10.0, 1000, 1e5, 1e6, 1e7, 1e8][Int(seed % 6)] * Double(g.integer(in: 1...9))
    let k0 = integerPartner ? Double(g.integer(in: 1...20)) : (Double(g.integer(in: 1...20000)) / 8)
    let u = Double(g.integer(in: 1...20))
    let x0 = u * Double(g.integer(in: 0...4)) / 4
    let b = x0 + q * k0
    let c0 = Double(g.integer(in: 1...5)) * (g.chance(0.5) ? 1 : -1)
    return p6LP(
        rows: [[1, q, 0, 0], [0, 1, 1, 2.5], [0, 0, 2, 3]], rl: [b, -.infinity, 1], ru: [b, k0 + 7.7, 12.5], c: [c0, 0, -1, -1],
        xl: [0, 0, 0, 0], xu: [u, k0 * 2 + 5, 9, 1], integer: integerPartner ? [1, 2] : [2])
}
/// x + M·y = b, 0 ≤ x ≤ M, y integer: the demand b = k·M + small.
func p6Capacity(_ M: Double, _ k: Double, _ small: Double, sign: Double) -> CompiledLP {
    p6LP(rows: [[1, M, 0, 0], [0, 1, 1, 2.5]], rl: [k * M + small, -.infinity], ru: [k * M + small, k + 5.3], c: [sign, 0, -1, -1], xl: [0, 0, 0, 0], xu: [M, 10, 9, 1], integer: [1, 2])
}
func p6Chain(_ seed: UInt64) -> CompiledLP {
    var g = SeededGenerator(seed: seed &* 7331 &+ 0xC4A)
    let t = g.integer(in: 3...25)
    let n = t + 3
    var at = [Double](repeating: 0, count: n)
    at[t] = Double(g.integer(in: 1...8)) / 4
    var rows = [[Double]](), rl = [Double](), ru = [Double]()
    let up = g.chance(0.5)
    let rs = [1.5, 2, 3, 5, 10]
    let base = rs[g.integer(in: 0...4)]
    let order = up ? Array((0..<t).reversed()) : Array(0..<t)
    var rhs = [Double](repeating: 0, count: t), rr = [Double](repeating: 0, count: t)
    for i in (0..<t).reversed() { rr[i] = base; rhs[i] = (at[i + 1] * (1 - base) * (g.chance(0.5) ? 1 : 0.5)); at[i] = base * at[i + 1] + rhs[i] }
    for i in order { var r = [Double](repeating: 0, count: n); r[i] = 1; r[i + 1] = -rr[i]; rows.append(r); rl.append(rhs[i]); ru.append(rhs[i]) }
    var last = [Double](repeating: 0, count: n); last[t] = 1; last[t + 1] = 2; last[t + 2] = 0.7; rows.append(last); rl.append(-.infinity); ru.append(at[t] + 5.1)
    if g.chance(0.5) { var r = [Double](repeating: 0, count: n); r[0] = 1; r[t + 1] = 1; r[t + 2] = 2; rows.append(r); rl.append(-.infinity); ru.append(at[0] + 3.3) }
    var c = [Double](repeating: 0, count: n); c[0] = g.chance(0.5) ? -1 : 1; c[t + 1] = -1; c[t + 2] = -0.3
    return p6LP(rows: rows, rl: rl, ru: ru, c: c, xl: [Double](repeating: 0, count: n), xu: (0..<n).map { $0 <= t ? (at[$0] * 2 + 3).rounded(.up) : 10 }, integer: [Int32(t + 1)])
}

@Suite struct P6Probe {
    typealias Rules = Presolve.Options.Rules
    /// The reduced problem under `rules`, searched without reduction, expanded, judged.
    func via(_ lp: CompiledLP, _ rules: Rules) async throws -> (kind: String, objective: Double?, violation: Double, fired: Int) {
        let pre = Presolve.run(lp, mode: .reduceMILP, options: .init(rules: rules))
        let fired = pre.statistics.fired(.doubletonEquations)
        if case .infeasible = pre.outcome { return ("infeasible", nil, 0, fired) }
        var x: [Double] = []
        if pre.reduced.n > 0 {
            let a = try await BranchAndBound(engine: Simplex(.dual), presolve: .boundsOnly, gap: Gap(relative: 0, absolute: 1e-9), deterministic: true).solve(pre.reduced, context: SolveContext())
            guard a.status == SolveStatus.optimal, let p = a.primal else { return ("\(a.status)", nil, 0, fired) }
            x = p
        }
        let full = pre.expandPrimal(x)
        let v = lp.maxViolation(at: full)
        let ok = IncumbentRule.admits(full, on: lp, feasibility: 1e-7)
        return (ok ? "optimal" : "REFUSED", lp.objective(at: full), max(v.bounds, v.rows), fired)
    }
    func campaign(_ name: String, _ count: UInt64, oracle: Bool, _ make: (UInt64) -> CompiledLP) async throws {
        let base = Rules.milp.subtracting(.doubletonEquations)
        let sets: [(String, Rules)] = [("all", base), ("milp", .milp), ("doubleton", .doubletonEquations), ("v01+d", Rules.v01.union(.doubletonEquations))]
        var bad = [Int](repeating: 0, count: 4), fired = [Int](repeating: 0, count: 4), worst = [Double](repeating: 0, count: 4), shown = 0
        var searchBad = 0
        for seed in 0..<count {
            let lp = make(seed)
            let off = try await BranchAndBound(engine: Simplex(.dual), presolve: .boundsOnly, gap: Gap(relative: 0, absolute: 1e-9), deterministic: true).solve(lp, context: SolveContext())
            var truth: Double? = off.status == SolveStatus.optimal ? off.objectiveValue : nil
            if oracle { if case .optimal(let o, _) = P6Support.optimum(of: lp) { truth = lp.sense == .maximize ? -o : o } }
            let on = try await BranchAndBound(engine: Simplex(.dual), presolve: .reduce, gap: Gap(relative: 0, absolute: 1e-9), deterministic: true).solve(lp, context: SolveContext())
            let tol = oracle ? 1e-9 : 1e-6
            func differs(_ status: String, _ o: Double?) -> Bool {
                if let truth { return !(status == "optimal" && abs((o ?? .nan) - truth) <= tol * max(1, abs(truth))) }
                return status == "optimal"
            }
            if differs("\(on.status)", on.objectiveValue) { searchBad += 1; if searchBad <= 4 { print("P6 | \(name) seed \(seed) SEARCH: off \(off.status) \(off.objectiveValue ?? .nan) on \(on.status) \(on.objectiveValue ?? .nan) \(on.warnings)") } }
            for (i, (label, rules)) in sets.enumerated() {
                let r = try await via(lp, rules)
                if r.fired > 0 { fired[i] += 1 }
                worst[i] = max(worst[i], r.violation)
                if differs(r.kind, r.objective) { bad[i] += 1; shown += 1; if shown <= 14 { print("P6 | \(name) seed \(seed) \(label): \(r) truth \(truth ?? .nan) off \(off.status)") } }
            }
        }
        print("P6 | \(name): \(count) models; search bad \(searchBad); per rule set (all, milp, doubleton, v01+d) bad \(bad), rule fired on \(fired), worst violation \(worst)")
    }


    @Test func probe4() async throws {
        func chain(_ r: Double, _ d: Double, _ U: Double, _ t: Int, _ s: Double) -> CompiledLP {
            let n = t + 2
            var rows = [[Double]](), rl = [Double](), ru = [Double]()
            for i in 0..<t { var row = [Double](repeating: 0, count: n); row[i] = 1; row[i + 1] = -r; rows.append(row); rl.append(d); ru.append(d) }
            var last = [Double](repeating: 0, count: n); last[t] = 1; last[t + 1] = 2; rows.append(last); rl.append(-.infinity); ru.append(U + 6.5)
            var c = [Double](repeating: 0, count: n); c[0] = s; c[t + 1] = -1
            return p6LP(rows: rows, rl: rl, ru: ru, c: c, xl: [Double](repeating: 0, count: n), xu: [Double](repeating: U, count: n), integer: [Int32(t + 1)])
        }
        for (r, d, U, t, s) in [(10.0, -1.0, 100.0, 8, 1.0), (10, -1, 100, 12, 1), (10, -1, 100, 15, 1), (10, -1, 100, 20, 1), (10, -1, 100, 20, -1), (10, -0.5, 100, 25, 1), (5, -0.5, 100, 30, -1), (1000, -1, 100, 3, 1), (1000, -1, 100, 5, 1), (1000, -1, 100, 7, 1), (1000, -1, 100, 7, -1), (1e6, -1, 100, 2, 1), (1e6, -1, 100, 3, 1)] {
            let lp = chain(r, d, U, t, s)
            let off = try await BranchAndBound(presolve: .boundsOnly).solve(lp, context: SolveContext())
            let on = try await BranchAndBound(presolve: .reduce).solve(lp, context: SolveContext())
            let pre = Presolve.run(lp, mode: .reduceMILP, options: .init(rules: .milp))
            print("P6 | search chain r \(r) d \(d) t \(t) s \(s): off \(off.status) \(off.objectiveValue ?? .nan) bound \(off.bound ?? .nan); reduce \(on.status) \(on.objectiveValue ?? .nan) bound \(on.bound ?? .nan) viol \(on.primal.map { "\(lp.maxViolation(at: $0))" } ?? "-") fired \(pre.statistics.fired(.doubletonEquations)) P6 \(pre.statistics.fired(.freeColumnSingletons))")
        }
        for q in [1e9, 1e12, 1e15] {
            let lp = p6LP(rows: [[1, q, 0], [0, 1, 1]], rl: [q + 0.5, -.infinity], ru: [q + 0.5, 5.5], c: [-1, 0, -1], xl: [0, 0, 0], xu: [1, 3, 9], integer: [2])
            let pre = Presolve.run(lp, mode: .reduceMILP, options: .init(rules: .milp))
            print("P6 | ratio \(q): fired \(pre.statistics.fired(.doubletonEquations)) \(pre.outcome) n \(pre.reduced.n) c \(pre.reduced.c)")
        }
    }
}
