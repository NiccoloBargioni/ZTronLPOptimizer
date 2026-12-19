// Review of PRE-10.5 (basis postsolve of rule P5). Findings fail on the code as it stands;
// the confirmations at the end pass.

import Testing
import ZTronLPCore
import ZTronLPNumerics
import ZTronLPTestSupport
@testable import ZTronLPCore

private let p5Only = Presolve.Options(rules: [.slackColumns])

private func reviewFactorable(_ basis: Basis, of lp: CompiledLP) -> Bool {
    guard basis.basic.count == lp.m, basis.status.filter({ $0 == .basic }).count == lp.m else { return false }
    if lp.m == 0 { return true }
    var factorization = DenseLUBasis()
    do {
        try factorization.refactor(basic: basis.basic, lp: lp)
        return true
    } catch {
        return false
    }
}

private func near(_ a: Double, _ b: Double) -> Bool { abs(a - b) <= 1e-9 * (1 + abs(b)) }

/// Whether a nonbasic status names the value `v` of a column with bounds `l`, `u`.
private func statusNamesValue(_ s: BasisStatus, _ v: Double, _ l: Double, _ u: Double) -> Bool {
    switch s {
    case .atLower: return l.isFinite && near(v, l)
    case .atUpper: return u.isFinite && near(v, u)
    case .fixed: return l == u && near(v, l)
    case .free: return !l.isFinite && !u.isFinite && v == 0
    case .basic: return l <= v && v <= u
    }
}

/// A small generator: m rows; row i holds x_i (coefficient 1, cost ±1, its own) and one or two
/// slacks (cost 0, coefficient ±{0.5, 1, 2, 3}), row bounds a range, an equation, or one-sided,
/// slack bounds finite, one-sided, fixed or free. The reduced point and basis are a vertex
/// by construction: per row either (α) x_i basic on a finite widened bound, the logical there,
/// or (β/γ) x_i nonbasic at its lower bound p strictly inside the widened row, the logical basic.
struct PRE105Family {
    let lp: CompiledLP
    let pre: Presolve
    let x: [Double]
    let y: [Double]
    let basis: Basis

    static func make(_ seed: UInt64) -> PRE105Family? {
        var g = PRE105SplitMix(seed)
        let m = 1 + Int(g.next() % 3)
        var rl = [Double](), ru = [Double]()
        var slackRow = [Int](), slackA = [Double](), sl = [Double](), su = [Double]()
        for i in 0..<m {
            let lo = Double(Int(g.next() % 7)) - 3
            switch g.next() % 4 {
            case 0: rl.append(lo); ru.append(lo + 1 + Double(g.next() % 4))
            case 1: rl.append(lo); ru.append(lo)
            case 2: rl.append(lo); ru.append(.infinity)
            default: rl.append(-.infinity); ru.append(lo)
            }
            let count = 1 + Int(g.next() % 2)
            for _ in 0..<count {
                slackRow.append(i)
                let mags: [Double] = [0.5, 1, 2, 3]
                slackA.append((g.next() % 2 == 0 ? 1 : -1) * mags[Int(g.next() % 4)])
                let b = Double(Int(g.next() % 5)) - 2
                switch g.next() % 6 {
                case 0, 1: sl.append(b); su.append(b + 1 + Double(g.next() % 3))
                case 2: sl.append(b); su.append(.infinity)
                case 3: sl.append(-.infinity); su.append(b)
                case 4: sl.append(b); su.append(b)
                default: sl.append(-.infinity); su.append(.infinity)
                }
            }
        }
        func build(xl: [Double], xu: [Double], c: [Double]) -> CompiledLP {
            let n = m + slackRow.count
            var rows = [[Double]](repeating: [Double](repeating: 0, count: n), count: m)
            for i in 0..<m { rows[i][i] = 1 }
            for (k, i) in slackRow.enumerated() { rows[i][m + k] = slackA[k] }
            return denseLP(rows: rows, rl: rl, ru: ru, c: c + [Double](repeating: 0, count: slackRow.count),
                           xl: xl + sl, xu: xu + su)
        }
        // First run: read the widened rows.
        let probe = build(xl: [Double](repeating: -50, count: m), xu: [Double](repeating: 50, count: m),
                          c: [Double](repeating: 1, count: m))
        let first = Presolve.run(probe, options: p5Only)
        guard first.outcome == .reduced, first.columnOrigin == (0..<m).map({ Int32($0) }), first.reduced.m == m
        else { return nil }
        var xl = [Double](), xu = [Double](), c = [Double](), x = [Double](), y = [Double]()
        var colStatus = [BasisStatus](), rowStatus = [BasisStatus]()
        for i in 0..<m {
            let wl = first.reduced.rl[i], wu = first.reduced.ru[i]
            let alpha = g.next() % 2 == 0 && (wl.isFinite || wu.isFinite)
            if alpha {
                let lowerSide = wl.isFinite && (!wu.isFinite || g.next() % 2 == 0)
                xl.append(-50); xu.append(50)
                x.append(lowerSide ? wl : wu)
                c.append(lowerSide ? 1 : -1)
                y.append(lowerSide ? 1 : -1)
                colStatus.append(.basic)
                rowStatus.append(wl == wu ? .fixed : (lowerSide ? .atLower : .atUpper))
            } else {
                if wl == wu { return nil }
                let u = 0.1 + 0.8 * Double(g.next() % 1000) / 1000
                let p: Double
                if wl.isFinite && wu.isFinite { p = wl + u * (wu - wl) }
                else if wl.isFinite { p = wl + 0.5 + 3 * u }
                else if wu.isFinite { p = wu - 0.5 - 3 * u }
                else { p = 6 * u - 3 }
                xl.append(p); xu.append(50); x.append(p); c.append(1); y.append(0)
                colStatus.append(.atLower)
                rowStatus.append(.basic)
            }
        }
        let lp = build(xl: xl, xu: xu, c: c)
        let pre = Presolve.run(lp, options: p5Only)
        guard pre.outcome == .reduced, pre.reduced.m == m, pre.reduced.n == m else { return nil }
        let status = colStatus + rowStatus
        let basic = status.indices.filter { status[$0] == .basic }.map { Int32($0) }
        return PRE105Family(lp: lp, pre: pre, x: x, y: y, basis: Basis(status: status, basic: basic))
    }
}

struct PRE105SplitMix {
    var state: UInt64
    init(_ seed: UInt64) { state = seed &+ 0x9E37_79B9_7F4A_7C15 }
    mutating func next() -> UInt64 {
        state = state &+ 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

@Suite("PRE-10.5 review")
struct PRE105ReviewTests {
    // MARK: Findings (fail on the code as it stands)

    /// F1 (high, live at PRE-10.6 when P5 joins the defaults). The forms the engines call,
    /// `expandBasis(_:)` and `expandBasis(_:duals:)`, give a slack in a row that is not an
    /// equation a status that disagrees with the value `expandPrimal` gives it, and the vertex
    /// that status describes is not the point, often not even feasible. Measured on the generated
    /// family (seeds 0..<400): see the counts in the message.
    @Test func formsWithoutThePointAgreeWithTheValues() {
        var instances = 0, slacks = 0, disagree = 0, infeasibleVertex = 0, rangeSlacks = 0
        var example = ""
        for seed in UInt64(0)..<400 {
            guard let f = PRE105Family.make(seed) else { continue }
            instances += 1
            let full = f.pre.expandPrimal(f.x)
            for basis in [f.pre.expandBasis(f.basis), f.pre.expandBasis(f.basis, duals: f.y)] {
                for j in f.lp.n - (f.lp.n - f.lp.m) ..< f.lp.n where j >= f.lp.m {
                    slacks += 1
                    let i = (0..<f.lp.m).first { f.lp.a.range(ofColumn: j).map { Int(f.lp.a.rowIndex[$0]) }.contains($0) }!
                    if f.lp.rl[i] != f.lp.ru[i] { rangeSlacks += 1 }
                    if !statusNamesValue(basis.status[j], full[j], f.lp.xl[j], f.lp.xu[j]) {
                        disagree += 1
                        // The vertex the statuses describe: the slack at the named bound, the rest of
                        // the row at the point. Is the row then inside its bounds?
                        let named = basis.status[j] == .atLower ? f.lp.xl[j] : f.lp.xu[j]
                        var act = 0.0
                        for p in f.lp.aT.colStart[i]..<f.lp.aT.colStart[i + 1] {
                            let k = Int(f.lp.aT.rowIndex[p])
                            act += f.lp.aT.values[p] * (k == j ? named : full[k])
                        }
                        if act < f.lp.rl[i] - 1e-9 || act > f.lp.ru[i] + 1e-9 { infeasibleVertex += 1 }
                        if example.isEmpty {
                            example = "seed \(seed) col \(j): status \(basis.status[j]) value \(full[j]) bounds [\(f.lp.xl[j]), \(f.lp.xu[j])], row \(i) [\(f.lp.rl[i]), \(f.lp.ru[i])] activity with the named bound \(act)"
                        }
                    }
                }
            }
        }
        #expect(disagree == 0, "instances \(instances), slack statuses \(slacks) (in non-equation rows \(rangeSlacks)), disagree \(disagree), vertex infeasible \(infeasibleVertex); first: \(example)")
    }

    /// F1 by hand, the author's own (β) example: 3 ≤ x + s ≤ 8, s in [1, 4], x = 0 at its lower
    /// bound, logical basic. `expandPrimal` gives s = 4; the forms without the point say
    /// `.atLower` (s = 1), which puts the row at 1 < 3: an infeasible vertex given as the basis.
    @Test func betaWithoutThePointNamesTheValue() {
        let lp = denseLP(rows: [[1, 1]], rl: [3], ru: [8], c: [1, 0], xl: [0, 1], xu: [20, 4])
        let pre = Presolve.run(lp, options: p5Only)
        let reduced = Basis(status: [.atLower, .basic], basic: [1])
        #expect(pre.expandPrimal([0]) == [0, 4])
        #expect(pre.expandBasis(reduced, duals: [0]).status == [.atLower, .atUpper, .basic])
        #expect(pre.expandBasis(reduced).status == [.atLower, .atUpper, .basic])
    }

    /// F2 (medium). With the point, case (α) does not read the value: on an equation whose reduced
    /// activity is inside the widened bound by an engine's tolerance (1e-9), the slack is called
    /// `.atUpper` while `expandPrimal` gives it upper − 1e-9/|a|. x + 1e-6·s = 5, s in [0, 1],
    /// x in [−20, 20]: widened 5 − 1e-6 ≤ x ≤ 5. The engine reports x = wl + 1e-9, logical atLower.
    @Test func alphaWithThePointAgreesWithTheValue() {
        let lp = denseLP(rows: [[1, 1e-6]], rl: [5], ru: [5], c: [1, 0], xl: [-20, 0], xu: [20, 1])
        let pre = Presolve.run(lp, options: p5Only)
        let wl = pre.reduced.rl[0]
        let x = wl + 1e-9
        let reduced = Basis(status: [.basic, .atLower], basic: [0])
        let value = pre.expandPrimal([x])[1]
        for basis in [pre.expandBasis(reduced, primal: [x]), pre.expandBasis(reduced, duals: [1], primal: [x])] {
            #expect(statusNamesValue(basis.status[1], value, 0, 1), "status \(basis.status[1]), value \(value), off by \(1 - value)")
        }
    }

    /// F3 (low). With the point, a reduced logical that is nonbasic `.free` (a free widened row)
    /// is handed through and the slack called `.free` (a free nonbasic is at 0), while
    /// `expandPrimal` gives it 3: x + s ≥ 3, s free, x = 0.
    @Test func handedThroughSlackWithThePointNamesTheValue() {
        let lp = denseLP(rows: [[1, 1]], rl: [3], ru: [.infinity], c: [1, 0], xl: [0, -.infinity], xu: [20, .infinity])
        let pre = Presolve.run(lp, options: p5Only)
        let reduced = Basis(status: [.basic, .free], basic: [0])
        let value = pre.expandPrimal([0])[1]
        let basis = pre.expandBasis(reduced, primal: [0])
        #expect(statusNamesValue(basis.status[1], value, -.infinity, .infinity), "status \(basis.status), value \(value)")
    }

    /// F4 (low). `reduceBasis` of a basis of the problem as given with a free slack nonbasic
    /// (`.free`, at 0) and its row's logical `.atLower`: x + s ≥ 3, s free, x basic at 3. The
    /// widened row is free, and the reduced logical keeps `.atLower`, a bound it does not have.
    @Test func reduceBasisNamesAFiniteBound() {
        let lp = denseLP(rows: [[1, 1]], rl: [3], ru: [.infinity], c: [1, 0], xl: [0, -.infinity], xu: [20, .infinity])
        let pre = Presolve.run(lp, options: p5Only)
        #expect(pre.reduced.rl == [-.infinity] && pre.reduced.ru == [.infinity])
        let original = Basis(status: [.basic, .free, .atLower], basic: [0])
        #expect(reviewFactorable(original, of: lp))
        let reduced = pre.reduceBasis(original)
        #expect(reduced.status[1] == .basic || reduced.status[1] == .free, "\(reduced.status)")
    }

    // MARK: Confirmations (pass)

    /// The forms with the point on the generated family: m basic columns, factorable, every slack
    /// status names its value, every logical names the row's activity, reduced costs from
    /// `expandDual` of the right sign, and reduce after expand gives the reduced basis back;
    /// expand after reduce gives the expanded basis back.
    @Test func formsWithThePointOnTheFamily() {
        var instances = 0, slacks = 0, basicSlacks = 0, alphaRows = 0
        for seed in UInt64(0)..<400 {
            guard let f = PRE105Family.make(seed) else { continue }
            instances += 1
            let full = f.pre.expandPrimal(f.x)
            let act = f.lp.rowActivity(full)
            let yFull = f.pre.expandDual(f.y)
            let d = f.lp.reducedCosts(forDuals: yFull)
            for basis in [f.pre.expandBasis(f.basis, primal: f.x), f.pre.expandBasis(f.basis, duals: f.y, primal: f.x)] {
                #expect(reviewFactorable(basis, of: f.lp), "seed \(seed): \(basis.status)")
                for j in f.lp.m..<f.lp.n {
                    slacks += 1
                    if basis.status[j] == .basic { basicSlacks += 1 }
                    #expect(statusNamesValue(basis.status[j], full[j], f.lp.xl[j], f.lp.xu[j]), "seed \(seed) col \(j): \(basis.status[j]) \(full[j])")
                }
                for i in 0..<f.lp.m {
                    let s = basis.status[f.lp.n + i]
                    if s != .basic { alphaRows += 1 }
                    #expect(statusNamesValue(s, act[i], f.lp.rl[i], f.lp.ru[i]), "seed \(seed) row \(i): \(s) \(act[i]) [\(f.lp.rl[i]), \(f.lp.ru[i])]")
                }
                for k in 0..<(f.lp.n + f.lp.m) {
                    switch basis.status[k] {
                    case .basic: #expect(abs(d[k]) <= 1e-9, "seed \(seed) \(k) basic d \(d[k])")
                    case .atLower: #expect(d[k] >= -1e-9, "seed \(seed) \(k) atLower d \(d[k])")
                    case .atUpper: #expect(d[k] <= 1e-9, "seed \(seed) \(k) atUpper d \(d[k])")
                    case .free: #expect(abs(d[k]) <= 1e-9)
                    case .fixed: break
                    }
                }
                #expect(f.pre.reduceBasis(basis).status == f.basis.status, "seed \(seed)")
                #expect(f.pre.expandBasis(f.pre.reduceBasis(basis), primal: f.x).status == basis.status, "seed \(seed)")
            }
        }
        #expect(instances > 150 && basicSlacks > 0 && alphaRows > 0, "instances \(instances), slacks \(slacks), basic \(basicSlacks), nonbasic logicals \(alphaRows)")
    }

    /// The tolerance case of the PRE-10.3 review with the logical basic: an equation whose r is
    /// 1e-9 inside the widened bound. The forms with the point make the slack basic (value
    /// upper − 1e-9/|a|) and the logical `.fixed`; the count holds and the basis factors.
    @Test func equationJustInsideWithLogicalBasic() {
        let lp = denseLP(rows: [[1, 2]], rl: [5], ru: [5], c: [1, 0], xl: [-20, 0], xu: [20, 1])
        let pre = Presolve.run(lp, options: p5Only)
        let x = pre.reduced.rl[0] + 1e-9
        let reduced = Basis(status: [.atLower, .basic], basic: [1])
        let lp2 = denseLP(rows: [[1, 2]], rl: [5], ru: [5], c: [1, 0], xl: [x, 0], xu: [20, 1])
        let pre2 = Presolve.run(lp2, options: p5Only)
        let value = pre2.expandPrimal([x])[1]
        let basis = pre2.expandBasis(reduced, primal: [x])
        #expect(basis.status == [.atLower, .basic, .fixed] && reviewFactorable(basis, of: lp2) && value < 1 && value > 1 - 1e-9)
        _ = pre
    }
}
