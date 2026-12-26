// Review of group MPR-01 (mode `.reduceMILP` and its primal postsolve): what the reviewer
// checked and found sound, where the group's own tests do not pin it, and a test for each
// mutant of the group's code that the group's tests let pass.

import Foundation
import Testing
@testable import ZTronLPCore
import ZTronLPTestSupport

/// The reviewer's oracle and models, shared by the confirmation and the finding suite.
enum ReviewMPR01Support {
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

    /// A small mixed model of the reviewer's, seeded: one to three integer columns with small
    /// whole (now and then half-integral) bounds, one to three continuous columns with every
    /// kind of bound (finite, half-bounded, free), two to four rows of every kind
    /// (≤, ≥, =, ranged) around a reference point that is a mixed-integer point of the
    /// model, so that most models are feasible; with plants for the rules that remove: a
    /// slack (P5), a free singleton in an equation (P6), a multiple of a continuous column
    /// (P8), a singleton row, a forcing row, a fixed column. About one model in ten has rows
    /// not built around the reference point.
    static func mixedModel(_ seed: UInt64) -> CompiledLP {
        var rng = SeededGenerator(seed: seed &* 7919 &+ 13)
        let nInt = rng.integer(in: 1...3)
        var nCont = rng.integer(in: 1...3)
        let wantsDuplicate = nCont >= 2 && rng.chance(0.3)
        if wantsDuplicate && nCont == 3 { nCont = 3 }
        let n = nInt + nCont
        let m = rng.integer(in: 2...4)
        var xl = [Double](repeating: 0, count: n)
        var xu = [Double](repeating: 0, count: n)
        var reference = [Double](repeating: 0, count: n)
        var integer: [Int32] = []
        for j in 0..<nInt {
            let low = Double(rng.integer(in: -1...1))
            let high = low + Double(rng.integer(in: 1...3))
            xl[j] = low
            xu[j] = high
            reference[j] = Double(rng.integer(in: Int(low)...Int(high)))
            if rng.chance(0.1) { xu[j] = high + 0.5 }
            if rng.chance(0.05) { xl[j] = low - 0.5 }
            integer.append(Int32(j))
        }
        for j in nInt..<n {
            switch rng.integer(in: 0...5) {
            case 0: xl[j] = 0; xu[j] = [1, 2.5, 4][rng.integer(in: 0...2)]
            case 1: xl[j] = -inf; xu[j] = inf
            case 2: xl[j] = 0; xu[j] = inf
            case 3: xl[j] = -2; xu[j] = 3
            case 4: xl[j] = -inf; xu[j] = Double(rng.integer(in: 0...3))
            default: xl[j] = 0.5; xu[j] = 3.5
            }
            let lo = xl[j].isFinite ? xl[j] : -2
            let hi = xu[j].isFinite ? xu[j] : 3
            reference[j] = (lo + (hi - lo) * Double(rng.integer(in: 0...4)) / 4)
        }
        let coefficients: [Double] = [-3, -2, -1, 1, 2, 3, 0.5, 1.5, -0.5]
        var rows = [[Double]](repeating: [Double](repeating: 0, count: n), count: m)
        for i in 0..<m {
            for j in 0..<n where rng.chance(0.6) { rows[i][j] = coefficients[rng.integer(in: 0...(coefficients.count - 1))] }
            if rows[i].allSatisfy({ $0 == 0 }) { rows[i][rng.integer(in: 0...(n - 1))] = 1 }
        }
        var c = (0..<n).map { _ in Double(rng.integer(in: -3...3)) }
        // Plants.
        if nCont >= 1 && rng.chance(0.35) {
            // A slack: a continuous column in one row, no cost.
            let j = nInt
            let keep = rng.integer(in: 0...(m - 1))
            for i in 0..<m where i != keep { rows[i][j] = 0 }
            if rows[keep][j] == 0 { rows[keep][j] = 1 }
            c[j] = 0
        }
        var freeRow: Int? = nil
        if nCont >= 2 && rng.chance(0.35) {
            // A free singleton: a free continuous column in one row, which is an equation.
            let j = nInt + 1
            let keep = rng.integer(in: 0...(m - 1))
            for i in 0..<m where i != keep { rows[i][j] = 0 }
            if rows[keep][j] == 0 { rows[keep][j] = [1, -2, 0.5][rng.integer(in: 0...2)] }
            if rng.chance(0.6) { xl[j] = -inf; xu[j] = inf }
            freeRow = keep
        }
        if wantsDuplicate {
            // The last continuous column is λ times the first.
            let source = nInt
            let copy = n - 1
            if copy != source {
                let lambda = [1.0, 2, -1, 0.5][rng.integer(in: 0...3)]
                for i in 0..<m { rows[i][copy] = lambda * rows[i][source] }
                c[copy] = lambda * c[source]
                if rows.allSatisfy({ $0[source] == 0 }) { rows[0][source] = 1; rows[0][copy] = lambda }
            }
        }
        if rng.chance(0.2) {
            // A singleton row.
            let i = rng.integer(in: 0...(m - 1))
            if i != freeRow {
                let j = rng.integer(in: 0...(n - 1))
                for t in 0..<n where t != j { rows[i][t] = 0 }
                if rows[i][j] == 0 { rows[i][j] = 2 }
            }
        }
        if rng.chance(0.15) {
            // A fixed column.
            let j = rng.integer(in: 0...(n - 1))
            if xl[j].isFinite { xu[j] = xl[j]; reference[j] = xl[j] }
        }
        for j in 0..<n where j < nInt {
            reference[j] = Swift.min(Swift.max(reference[j], (xl[j] - 1e-9).rounded(.up)), (xu[j] + 1e-9).rounded(.down))
        }
        for j in nInt..<n { reference[j] = Swift.min(Swift.max(reference[j], xl[j]), xu[j]) }
        let aroundReference = !rng.chance(0.1)
        var rl = [Double](repeating: -inf, count: m)
        var ru = [Double](repeating: inf, count: m)
        for i in 0..<m {
            var activity = 0.0
            for j in 0..<n { activity += rows[i][j] * reference[j] }
            if !aroundReference { activity += Double(rng.integer(in: -3...3)) }
            let slack = [0, 0.5, 1, 2][rng.integer(in: 0...3)]
            if i == freeRow {
                rl[i] = activity; ru[i] = activity
                continue
            }
            switch rng.integer(in: 0...4) {
            case 0: ru[i] = activity + slack
            case 1: rl[i] = activity - slack
            case 2: rl[i] = activity; ru[i] = activity
            case 3: rl[i] = activity - slack; ru[i] = activity + 1
            default:
                // Forcing at the reference where it can be: the row's least activity.
                var least = 0.0
                for j in 0..<n where rows[i][j] != 0 {
                    least += rows[i][j] > 0 ? rows[i][j] * xl[j] : rows[i][j] * xu[j]
                }
                ru[i] = least.isFinite && rng.chance(0.5) ? least : activity + slack
            }
        }
        let sense: ObjectiveSense = rng.chance(0.15) ? .maximize : .minimize
        return denseLP(rows: rows, rl: rl, ru: ru, c: c, xl: xl, xu: xu, sense: sense, integer: integer)
    }

    /// How a presolve of `lp` compares with the oracle: `nil` where it agrees, else what
    /// differs. The reduced problem is solved by the same oracle and its optimum expanded.
    static func disagreement(_ lp: CompiledLP, _ pre: Presolve, tolerance: Double = 1e-7) -> String? {
        let truth = optimum(of: lp)
        if truth == .refused || truth == .unbounded { return nil }
        if case .infeasible(let reason) = pre.outcome {
            if case .optimal = truth { return "declared infeasible (\(reason)), the model has the optimum \(truth)" }
            return nil
        }
        let inner: Answer = pre.outcome == .solved ? .optimal(objective: pre.reduced.c0, point: []) : optimum(of: pre.reduced)
        guard case .optimal(let objective, _) = truth else {
            if case .optimal(_, let point) = inner {
                let x = pre.expandPrimal(point)
                let v = lp.maxViolation(at: x)
                if v.bounds <= 1e-9 && v.rows <= 1e-9 && isIntegral(x, lp) {
                    return "the model is infeasible by the oracle, the expanded reduced optimum \(x) holds it"
                }
            }
            return nil
        }
        switch inner {
        case .refused: return nil
        case .infeasible: return "the reduced problem has no point, the model has the optimum \(objective)"
        case .unbounded: return "the reduced problem is unbounded, the model has the optimum \(objective)"
        case .optimal(_, let point):
            let x = pre.expandPrimal(point)
            let v = lp.maxViolation(at: x)
            var what: [String] = []
            if !isIntegral(x, lp) { what.append("not integral") }
            if v.bounds > tolerance || v.rows > tolerance { what.append("violation \(v)") }
            let value = lp.internalObjective(at: x)
            if abs(value - objective) > tolerance * Swift.max(1, abs(objective)) {
                what.append("objective \(value), the optimum is \(objective)")
            }
            return what.isEmpty ? nil : "expanded \(x): " + what.joined(separator: "; ")
        }
    }

    static func isIntegral(_ x: [Double], _ lp: CompiledLP) -> Bool {
        lp.integerColumns.allSatisfy { x[Int($0)] == x[Int($0)].rounded() }
    }
}

extension ReviewMPR01Support {
    /// FNV-1a over the bytes of `text`, continued in `hash`.
    static func mix(_ text: String, into hash: inout UInt64) {
        for byte in text.utf8 { hash = (hash ^ UInt64(byte)) &* 0x100_0000_01b3 }
    }

    static func bits(_ v: [Double]) -> [UInt64] { v.map(\.bitPattern) }

    /// One number for everything a presolve result shows: outcome, mapping, the reduced
    /// problem whole (bounds, row bounds, costs, constant, matrix, integer marks), the
    /// statistics, the record of an unbounded column, and what the three postsolve maps
    /// return on fixed arguments (a point at the reduced bounds' midpoints, or 0 where one
    /// is infinite; duals 1, −1, 2, …; the all-logical basis).
    static func fingerprint(_ pre: Presolve) -> UInt64 {
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        let r = pre.reduced
        mix("\(pre.outcome) \(pre.columnOrigin) \(pre.rowOrigin) \(bits(r.xl)) \(bits(r.xu)) \(bits(r.rl)) \(bits(r.ru)) \(bits(r.c)) \(r.c0.bitPattern)", into: &hash)
        mix("\(r.a.colStart) \(r.a.rowIndex) \(bits(r.a.values)) \(r.integerColumns) \(pre.statistics) \(String(describing: pre.unboundedColumn)) \(pre.unboundedDirection.bitPattern) \(pre.usedRulesBeyondV01)", into: &hash)
        if case .infeasible = pre.outcome { return hash }
        let point = (0..<r.n).map { k -> Double in
            let mid = 0.5 * (r.xl[k] + r.xu[k])
            return mid.isFinite ? mid : (r.xl[k].isFinite ? r.xl[k] : (r.xu[k].isFinite ? r.xu[k] : 0))
        }
        mix("\(bits(pre.expandPrimal(point)))", into: &hash)
        let duals = (0..<r.m).map { i in Double(i % 2 == 0 ? i + 1 : -i) }
        mix("\(bits(pre.expandDual(duals)))", into: &hash)
        let basis = pre.expandBasis(Basis.allLogical(for: r))
        mix("\(basis)", into: &hash)
        return hash
    }

    /// The families the reviewer's fingerprint reads: the planted LPs of PRE-17.3 (seeds
    /// 0..<lps), the planted MILPs of MPR-01.3 on the same seeds, the reviewer's mixed models
    /// (0..<mixed), and the pure-integer instances of MPR-01.4 (0..<40).
    static func fingerprintFamilies(lps: UInt64, mixed: UInt64) -> [(String, CompiledLP)] {
        var models: [(String, CompiledLP)] = []
        for seed in 0..<lps { models.append(("planted LP \(seed)", PresolveMILPTests.plantedLP(seed))) }
        for seed in 0..<lps { models.append(("planted MILP \(seed)", PresolveMILPTests.plantedMILP(seed).lp)) }
        for seed in 0..<mixed { models.append(("mixed \(seed)", mixedModel(seed))) }
        for seed in 0..<UInt64(40) { models.append(("leaving \(seed)", PresolveMILPTests.leavingInstance(seed))) }
        return models
    }

    /// The runs the fingerprint reads: mode `.full` and mode `.boundsOnly` under the default
    /// rules, `.full` under the default rules without integer rounding (the paths of
    /// MPR-01.4 that the default rules do not reach), `.boundsOnly` under `Rules.milp`.
    static let fingerprintRuns: [(String, Presolve.Mode, Presolve.Options.Rules)] = [
        ("full/all", .full, .all), ("boundsOnly/all", .boundsOnly, .all),
        ("full/all-rounding", .full, Presolve.Options.Rules.all.subtracting(.integerRounding)),
        ("boundsOnly/milp", .boundsOnly, .milp),
    ]
}

extension ReviewMPR01Support {
    /// `mixedModel(seed)` with noise at the size of the feasibility tolerance: each finite
    /// row side moved by one of 0, ±3e-8, ±6e-8, ±1.2e-7, and a row now and then scaled by
    /// 1000 or 1/1000 (bounds with it), so that M1's crossings within the tolerance, the
    /// singleton rows' and P6's tolerances are met.
    static func noisyModel(_ seed: UInt64) -> CompiledLP {
        let lp = mixedModel(seed)
        var rng = SeededGenerator(seed: seed &* 104_729 &+ 77)
        var rows = [[Double]](repeating: [Double](repeating: 0, count: lp.n), count: lp.m)
        for j in 0..<lp.n {
            for p in lp.a.colStart[j]..<lp.a.colStart[j + 1] { rows[Int(lp.a.rowIndex[p])][j] = lp.a.values[p] }
        }
        var rl = lp.rl
        var ru = lp.ru
        let shifts = [0, 3e-8, -3e-8, 6e-8, -6e-8, 1.2e-7, -1.2e-7]
        for i in 0..<lp.m {
            if rl[i].isFinite { rl[i] += shifts[rng.integer(in: 0...(shifts.count - 1))] }
            if ru[i].isFinite { ru[i] += shifts[rng.integer(in: 0...(shifts.count - 1))] }
            if rl[i] > ru[i] { rl[i] = ru[i] }
            if rng.chance(0.25) {
                let s = rng.chance(0.5) ? 1000.0 : 0.001
                rows[i] = rows[i].map { $0 * s }
                rl[i] *= s
                ru[i] *= s
            }
        }
        var xl = lp.xl
        var xu = lp.xu
        let mask = lp.integerMask()
        for j in 0..<lp.n where !mask[j] && rng.chance(0.3) {
            if xu[j].isFinite { xu[j] += shifts[rng.integer(in: 0...(shifts.count - 1))] }
            if xl[j] > xu[j] { xl[j] = xu[j] }
        }
        return denseLP(rows: rows, rl: rl, ru: ru, c: lp.c, xl: xl, xu: xu, sense: lp.sense, integer: lp.integerColumns)
    }
}

extension ReviewMPR01Support {
    /// A coarser comparison for models with tolerance-sized noise: "infeasible" (declared
    /// infeasible, the oracle has an optimum), "lost" (the expanded reduced optimum is worse
    /// than the oracle's by more than 1e-6 relative), "violated" (it misses the model by more
    /// than 1e-6), "better" (it is better than the oracle's optimum and misses the model by
    /// more than 1e-7: a point the tolerance does not admit), else nil.
    static func category(_ lp: CompiledLP, _ pre: Presolve, truth: Answer) -> String? {
        guard case .optimal(let objective, _) = truth else { return nil }
        if case .infeasible = pre.outcome { return "infeasible" }
        let inner: Answer = pre.outcome == .solved ? .optimal(objective: pre.reduced.c0, point: []) : optimum(of: pre.reduced)
        switch inner {
        case .refused: return nil
        case .infeasible: return "reduced-infeasible"
        case .unbounded: return "reduced-unbounded"
        case .optimal(_, let point):
            let x = pre.expandPrimal(point)
            let v = lp.maxViolation(at: x)
            let value = lp.internalObjective(at: x)
            let size = Swift.max(1, abs(objective))
            if !isIntegral(x, lp) { return "not-integral" }
            if v.bounds > 1e-6 || v.rows > 1e-6 { return "violated" }
            if value > objective + 1e-6 * size { return "lost" }
            if value < objective - 1e-6 * size && (v.bounds > 1e-7 || v.rows > 1e-7) { return "better" }
            return nil
        }
    }
}

@Suite("Review MPR-01: confirmations")
struct ReviewMPR01ConfirmationTests {
    /// Items 1 and 2 of the brief: the default paths are what they were before the group, bit
    /// for bit. Over 420 models (40 planted LPs and 40 planted MILPs of `PresolveMILPTests`,
    /// 300 seeded mixed models, the 40 `leavingInstance`s) and three runs (mode `.full` under
    /// the default rules, mode `.boundsOnly` under the default rules and under `Rules.milp`),
    /// the fingerprint of everything a result shows (outcome, mapping, the whole reduced
    /// problem, statistics, the unbounded record, `expandPrimal`, `expandDual`, `expandBasis`
    /// of fixed vectors) hashes to the number computed on the tree with the group's source
    /// hunks reversed (`scratch/fp-before.txt`; the same 1260 lines after the group).
    @Test func theDefaultPathsAreThoseOfBeforeTheGroupBitForBit() {
        let runs = ReviewMPR01Support.fingerprintRuns.filter { $0.0 != "full/all-rounding" }
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        var lines = 0
        for (name, lp) in ReviewMPR01Support.fingerprintFamilies(lps: 40, mixed: 300) {
            for (label, mode, rules) in runs {
                // (PRE-23.5: `.integerRows` joined `Rules.all` after the number was recorded;
                // the runs keep the rule sets they were recorded with.)
                // (§13.17 item 106: the same for the reading of rule P8 for a near multiple
                // of a column, `.left` by default since 2026-12-25; the runs keep the reading
                // they were recorded with, and the number is unchanged. By the default:
                // `PresolveMILPTests.theFingerprintOfProbingsFamiliesWithTheDoubletonRule`.)
                let pre = Presolve.run(
                    lp, mode: mode, options: .init(rules: rules.subtracting(.integerRows), nearDuplicateColumns: .acceptedInsideRange))
                ReviewMPR01Support.mix("\(name)\t\(label)\t\(ReviewMPR01Support.fingerprint(pre))\n", into: &hash)
                lines += 1
            }
        }
        #expect(lines == 1260)
        // Repair of 2026-12-24 (§13.17 item 100, `theDefaultSearchHasNoValueThatNoPointHas`): in
        // mode `.boundsOnly` the engine gets the end of a continuous column as it was computed and
        // no longer that end moved outward (`handOnPlainEnds()`). That mode is the default path
        // of the search, and the repair is in it on purpose. Model by model (50 planted LPs, 50
        // planted MILPs, 300 mixed models, 40 leaving instances): the runs of mode `.full` give
        // the bits they gave; in mode `.boundsOnly` bounds of continuous columns move on 48 of
        // the planted LPs, 48 of the planted MILPs and one mixed model, each by no more than
        // 1.5e-14 of the larger of 1 and its size, and nothing else moves: no outcome, no
        // structure, no other number. With the ends as before the number is the old one, the
        // one computed on the tree with the group's source hunks reversed.
        // Before it the fingerprint was 12_988_491_856_006_460_258.
        // Repair of 2026-12-24 (finding C of the closing review of PRE-15): no column is recorded as
        // improving forever for a cost that is no more than what was rounded in its numbers.
        // The planted problems 15, 22 and 37 (LP and MILP) had such a record; every other line is what it was.
        // Before it the fingerprint was 14_038_587_896_480_555_846.
        #expect(hash == 9_556_618_851_407_306_446, "the default paths changed: \(hash)")
    }

    /// Items 3 and 4: on 300 seeded mixed models (1 to 3 integer and 1 to 3 continuous columns,
    /// every kind of bound, 2 to 4 rows, plants for P5, P6, P8, singleton rows, fixed columns
    /// and forcing rows), mode `.reduceMILP` under `Rules.milp` answers as brute force does:
    /// the same verdict, and where there is an optimum the reduced problem's optimum expands
    /// to a point with whole integer columns, within 1e-9 of every bound and row, at the
    /// optimal objective within 1e-9. (3000 seeds were run the same way in the review: none
    /// disagrees.) The rules the group touches fire on these models.
    @Test func reduceMILPKeepsTheMixedIntegerOptimumOfSeededModels() {
        var fired: [String: Int] = [:]
        for seed in UInt64(0)..<300 {
            let lp = ReviewMPR01Support.mixedModel(seed)
            let pre = Presolve.run(lp, mode: .reduceMILP, options: .init(rules: .milp))
            let what = ReviewMPR01Support.disagreement(lp, pre, tolerance: 1e-9)
            #expect(what == nil, "seed \(seed): \(what ?? "")")
            for (rule, label) in [(Presolve.Options.Rules.boundTightening, "M1"), (.slackColumns, "P5"), (.freeColumnSingletons, "P6"), (.duplicateColumns, "P8"), (.forcingRows, "P3"), (.dominatedColumns, "P4")]
            where pre.statistics.fired(rule) > 0 {
                fired[label, default: 0] += 1
            }
        }
        print("Review MPR-01 confirmations: rules fired on the 300 mixed models: \(fired.sorted { $0.key < $1.key })")
        for label in ["M1", "P4", "P5", "P6", "P8"] { #expect((fired[label] ?? 0) > 0, "\(label) never fired") }
    }

    /// Decision 3 under tolerances: on 400 models with noise at the size of the feasibility
    /// tolerance (`noisyModel`), wherever P6 fired in mode `.reduceMILP` and the reduced
    /// problem has an optimum, the expanded point has whole integer columns and misses no
    /// bound or row of the model by more than the feasibility tolerance (1e-7).
    @Test func m1InFrontOfP6StaysWithinTheToleranceOnNoisyModels() {
        var seen = 0
        var worst = 0.0
        for seed in UInt64(0)..<400 {
            let lp = ReviewMPR01Support.noisyModel(seed)
            let pre = Presolve.run(lp, mode: .reduceMILP, options: .init(rules: .milp))
            guard pre.statistics.fired(.freeColumnSingletons) > 0 else { continue }
            if case .infeasible = pre.outcome { continue }
            let point: [Double]
            if pre.outcome == .solved {
                point = []
            } else if case .optimal(_, let p) = ReviewMPR01Support.optimum(of: pre.reduced) {
                point = p
            } else { continue }
            let x = pre.expandPrimal(point)
            let v = lp.maxViolation(at: x)
            worst = Swift.max(worst, v.bounds, v.rows)
            seen += 1
            #expect(ReviewMPR01Support.isIntegral(x, lp), "seed \(seed): \(x)")
            #expect(v.bounds <= 1e-7 && v.rows <= 1e-7, "seed \(seed): \(v)")
        }
        print("Review MPR-01 confirmations: P6 fired on \(seen) noisy models; the worst miss \(worst)")
        #expect(seen > 10)
    }

    /// Item 4: `expandDual`, `expandBasis` and `expandPrimalRay` of a result of mode
    /// `.reduceMILP` return vectors of the original's shape (m duals; n + m statuses with m
    /// basic; n entries), as the doc comment of `hasDualPostsolve` says, on 200 mixed models.
    @Test func thePostsolveMapsOfAReduceMILPResultHaveTheShapeOfTheModel() {
        var reduced = 0
        for seed in UInt64(0)..<200 {
            let lp = ReviewMPR01Support.mixedModel(seed)
            let pre = Presolve.run(lp, mode: .reduceMILP, options: .init(rules: .milp))
            guard pre.outcome == .reduced else { continue }
            reduced += 1
            let r = pre.reduced
            #expect(pre.expandDual([Double](repeating: 0, count: r.m)).count == lp.m, "seed \(seed)")
            let basis = pre.expandBasis(Basis.allLogical(for: r))
            #expect(basis.status.count == lp.n + lp.m && basis.basic.count == lp.m, "seed \(seed)")
            #expect(basis.status.filter { $0 == .basic }.count == lp.m, "seed \(seed)")
            #expect(pre.expandPrimalRay([Double](repeating: 0, count: r.n)).count == lp.n, "seed \(seed)")
            #expect(!pre.hasDualPostsolve, "seed \(seed)")
        }
        #expect(reduced > 20)
    }

    /// Kills mutant "allows-superset" (`allows` reading `!S.isSuperset(of: rule)`, the same
    /// answer for every single member the rules ask with): its doc comment says a set of
    /// several members is allowed on an integer column only when it holds none of the three.
    @Test func aSetOfSeveralMembersIsAllowedOnAnIntegerColumnOnlyWithoutTheThree() {
        let lp = denseLP(rows: [[1, 1]], rl: [-inf], ru: [5], c: [1, 1], xl: [0, 0], xu: [3, 3], integer: [0])
        let ws = PresolveWorkspace(lp, tolerances: .default, mode: .reduceMILP, options: .init(rules: .milp))
        #expect(!ws.allows([.slackColumns, .fixedColumns], column: 0))
        #expect(!ws.allows([.duplicateColumns, .forcingRows], column: 0))
        #expect(ws.allows([.fixedColumns, .forcingRows], column: 0))
        #expect(ws.allows([.slackColumns, .freeColumnSingletons, .duplicateColumns], column: 1))
    }

    /// Kills mutant "fixed-no-setbounds" (no `setBounds` to the whole value before the column
    /// leaves): `fixedColumns()` says an integer column fixed within the snap of a whole
    /// number "is fixed at that number first and leaves there". Without integer rounding
    /// among the rules, x0 fixed at 2 + 1e-10 ends with both working bounds at 2, leaves at
    /// 2, and the row's side moves by 2.
    @Test func aFixedIntegerColumnWithinTheSnapIsFixedAtTheWholeNumberFirst() {
        let lp = denseLP(rows: [[1, 1]], rl: [-inf], ru: [5], c: [1, -1], xl: [2 + 1e-10, 0], xu: [2 + 1e-10, 10], integer: [0])
        var ws = PresolveWorkspace(
            lp, tolerances: .default, mode: .reduceMILP,
            options: .init(rules: Presolve.Options.Rules.milp.subtracting(.integerRounding)))
        #expect(ws.fixedColumns() == nil)
        #expect(!ws.columnActive[0])
        #expect(ws.xl[0] == 2 && ws.xu[0] == 2, "bounds \(ws.xl[0]), \(ws.xu[0])")
        #expect(ws.ru[0] == 3)
    }

    /// R3 of the review, settled 2026-12-22 (wording only; §13.17 item 58 (h)): five doc
    /// comments said M1 runs in mode `.boundsOnly` only (or that the rule's postsolve is the
    /// identity), which MPR-01.3 made false. The five sentences are quoted as they stood; the
    /// test, unchanged from the finding suite where it was red with all five present, passes
    /// now that none is there.
    @Test func noDocCommentSaysM1RunsInModeBoundsOnlyOnly() throws {
        let model = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Sources/ZTronLPCore/Model")
        let stale: [(file: String, text: String)] = [
            ("Presolve.swift", "its postsolve is complete; M1 has none to complete, since it runs in mode\n            /// `.boundsOnly` only"),
            ("Presolve.swift", "bound tightening by activity (rule M1, mode `.boundsOnly` only)"),
            ("PresolveWorkspace.swift", "columns) at which at least one bound of the column was replaced (mode `.boundsOnly`\n    /// only; no step)"),
            ("PresolveWorkspace.swift", "`boundTightening()`: only when `rules` names it, and in mode `.boundsOnly` only;"),
            ("PresolveRules+MILP.swift", "// A rule of mode `.boundsOnly`, the mode branch and bound uses: every row and column stays,\n// no step is recorded and the postsolve is the identity."),
        ]
        var present: [String] = []
        for (file, text) in stale {
            let source = try String(contentsOf: model.appendingPathComponent(file), encoding: .utf8)
            if source.contains(text) { present.append("\(file): \(text.prefix(70))…") }
        }
        print("Review MPR-01 R3: \(present.count) of \(stale.count) stale sentences present")
        #expect(present.isEmpty, "stale: \(present)")
    }
}
