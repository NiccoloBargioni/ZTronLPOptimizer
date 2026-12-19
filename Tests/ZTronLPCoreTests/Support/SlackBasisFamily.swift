// A generator of small problems with slacks and a vertex of the reduced problem, written by
// the reviewer of PRE-10.5 (2026-12-12) and kept for the tests of its review: the findings
// in PresolveReviewFindingTests.swift and the confirmations in PresolveTests+ReviewGaps.swift.
// Report: verification/implementation/handoff/review-pre10/PRE-10.5/report.md.

import ZTronLPCore
import ZTronLPNumerics
import ZTronLPTestSupport
@testable import ZTronLPCore

/// A small generator: m rows; row i holds x_i (coefficient 1, cost ±1, its own) and one or two
/// slacks (cost 0, coefficient ±{0.5, 1, 2, 3}), row bounds a range, an equation, or one-sided,
/// slack bounds finite, one-sided, fixed or free. The reduced point and basis are a vertex
/// by construction: per row either (α) x_i basic on a finite widened bound, the logical there,
/// or (β/γ) x_i nonbasic at its lower bound p strictly inside the widened row, the logical basic.
struct SlackBasisFamily {
    let lp: CompiledLP
    let pre: Presolve
    let x: [Double]
    let y: [Double]
    let basis: Basis

    static func make(_ seed: UInt64) -> SlackBasisFamily? {
        var g = SlackBasisSplitMix(seed)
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
        let first = Presolve.run(probe, options: .init(rules: [.slackColumns]))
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
        let pre = Presolve.run(lp, options: .init(rules: [.slackColumns]))
        guard pre.outcome == .reduced, pre.reduced.m == m, pre.reduced.n == m else { return nil }
        let status = colStatus + rowStatus
        let basic = status.indices.filter { status[$0] == .basic }.map { Int32($0) }
        return SlackBasisFamily(lp: lp, pre: pre, x: x, y: y, basis: Basis(status: status, basic: basic))
    }
}

struct SlackBasisSplitMix {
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

extension SlackBasisFamily {
    /// Whether `basis` has m basic columns and its basis matrix factors.
    static func isFactorable(_ basis: Basis, of lp: CompiledLP) -> Bool {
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

    /// Whether a status names the value `v` of a column or a row with bounds `l`, `u`: a
    /// nonbasic one sits on the bound it names (to 1e-9 relative), a free one at 0, a basic
    /// one inside.
    static func statusNamesValue(_ s: BasisStatus, _ v: Double, _ l: Double, _ u: Double) -> Bool {
        func near(_ a: Double, _ b: Double) -> Bool { abs(a - b) <= 1e-9 * (1 + abs(b)) }
        switch s {
        case .atLower: return l.isFinite && near(v, l)
        case .atUpper: return u.isFinite && near(v, u)
        case .fixed: return l == u && near(v, l)
        case .free: return !l.isFinite && !u.isFinite && v == 0
        case .basic: return l <= v && v <= u
        }
    }
}
