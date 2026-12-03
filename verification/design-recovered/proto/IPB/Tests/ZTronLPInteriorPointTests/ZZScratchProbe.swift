import Testing
import Foundation
import ZTronLPCore
import ZTronLPNumerics
@testable import ZTronLPInteriorPoint
import ZTronLPSimplex
import ZTronLPTestSupport

private let inf = Double.infinity

private func mk(
    _ m: Int, _ n: Int, _ e: [(Int, Int, Double)], c: [Double], c0: Double = 0, sense: ObjectiveSense = .minimize,
    xl: [Double], xu: [Double], rl: [Double], ru: [Double]
) -> CompiledLP {
    CompiledLP(
        a: SparseCSC.fromTriplets(rows: m, cols: n, e.map { (row: $0.0, col: $0.1, value: $0.2) }), c: c, c0: c0,
        sense: sense, xl: xl, xu: xu, rl: rl, ru: ru)
}

private func f(_ v: Double) -> String { String(format: "%.3e", v) }

/// Violations measured three ways: absolute, relative to 1+|bound|, relative to 1+sum of |terms|.
private func violations(_ lp: CompiledLP, _ x: [Double]) -> (abs: Double, relBound: Double, relTerms: Double, worstRow: Int, worstTerms: Double) {
    let act = lp.rowActivity(x)
    var terms = [Double](repeating: 0, count: lp.m)
    for j in 0..<lp.n {
        for p in lp.a.colStart[j]..<lp.a.colStart[j + 1] { terms[Int(lp.a.rowIndex[p])] += abs(lp.a.values[p] * x[j]) }
    }
    var a = 0.0, rb = 0.0, rt = 0.0, wr = -1, wt = 0.0
    for i in 0..<lp.m {
        let lo = lp.rl[i] - act[i], up = act[i] - lp.ru[i]
        let v = max(lo, up, 0)
        let bound = lo > up ? lp.rl[i] : lp.ru[i]
        if v > a { a = v; wr = i; wt = terms[i] }
        if v > 0 {
            rb = max(rb, v / (1 + abs(bound)))
            rt = max(rt, v / (1 + terms[i]))
        }
    }
    for j in 0..<lp.n {
        let v = max(lp.xl[j] - x[j], x[j] - lp.xu[j], 0)
        if v > a { a = v; wr = -2 - j; wt = abs(x[j]) }
        if v > 0 {
            let bound = lp.xl[j] - x[j] > x[j] - lp.xu[j] ? lp.xl[j] : lp.xu[j]
            rb = max(rb, v / (1 + abs(bound)))
            rt = max(rt, v / (1 + abs(x[j])))
        }
    }
    return (a, rb, rt, wr, wt)
}

/// Dual objective of the minimization form from row duals y and reduced costs d = c - A'y:
/// sum over rows (y>0: rl*y, y<0: ru*y) + sum over cols (d>0: xl*d, d<0: xu*d) + c0. -inf if unbounded side.
private func dualObjective(_ lp: CompiledLP, yReported: [Double]) -> (value: Double, infeas: Double) {
    let flip: Double = lp.sense == .maximize ? -1 : 1
    let y = yReported.map { flip * $0 }
    let d = lp.reducedCosts(forDuals: y)
    var total = lp.c0
    var infeas = 0.0
    for i in 0..<lp.m {
        if y[i] > 0 {
            if lp.rl[i] > -inf { total += lp.rl[i] * y[i] } else { infeas = max(infeas, y[i]) }
        } else if y[i] < 0 {
            if lp.ru[i] < inf { total += lp.ru[i] * y[i] } else { infeas = max(infeas, -y[i]) }
        }
    }
    for j in 0..<lp.n {
        if d[j] > 0 {
            if lp.xl[j] > -inf { total += lp.xl[j] * d[j] } else { infeas = max(infeas, d[j]) }
        } else if d[j] < 0 {
            if lp.xu[j] < inf { total += lp.xu[j] * d[j] } else { infeas = max(infeas, -d[j]) }
        }
    }
    return (total, infeas)
}

private func describe(_ label: String, _ lp: CompiledLP, _ a: InteriorPointAnalysis, known: Double?) -> String {
    var line = "\(label): \(a.status) it=\(a.iterations) mu=\(f(a.finalMu)) pr=\(f(a.primalResidual)) dr=\(f(a.dualResidual))"
    if let o = a.objectiveValue { line += " obj=\(o)" }
    if let known, let o = a.objectiveValue { line += " objErr=\(f(abs(o - known) / max(1, abs(known))))" }
    if let x = a.primal, a.status.hasSolution {
        let v = violations(lp, x)
        line += " viol(abs=\(f(v.abs)) relBound=\(f(v.relBound)) relTerms=\(f(v.relTerms)) worst=\(v.worstRow) terms=\(f(v.worstTerms)))"
        if let y = a.dual {
            let dobj = dualObjective(lp, yReported: y)
            let pobj = lp.internalObjective(at: x)
            line += " pobjMin=\(pobj) dobjMin=\(dobj.value) gapAbs=\(f(abs(pobj - dobj.value))) dinf=\(f(dobj.infeas))"
        }
    }
    line += " W=\(a.warnings.count)"
    if let c = a.crossover { line += " xo=\(c.status)/\(c.iterations)" }
    return line
}

@Suite struct ZZScratchProbe {
    @Test func bigbox() async throws {
        for B in [1e2, 1e4, 1e6, 1e8, 1e9, 1e10, 1e11] {
            let lp = mk(2, 2, [(0, 0, 1), (0, 1, 2), (1, 0, 2), (1, 1, 1)], c: [1, 1], xl: [-B, -B], xu: [B, B], rl: [1, 1], ru: [inf, inf])
            for (name, s) in [("none", InteriorPoint(crossover: .none)), ("none-nopre", InteriorPoint(crossover: .none, presolve: false)), ("lite", InteriorPoint())] {
                let a = try await s.solve(lp)
                print("PROBE bigbox B=\(B) \(describe(name, lp, a, known: 2.0 / 3))")
            }
        }
    }

    @Test func netlibNone() async throws {
        for instance in ReferenceValues.netlib {
            let lp = try NetlibFixtures.load(instance.name)
            for (name, s) in [("none", InteriorPoint(crossover: .none)), ("lite", InteriorPoint())] {
                let a = try await s.solve(lp)
                print("PROBE netlib \(instance.name) \(describe(name, lp, a, known: instance.optimalObjective))")
            }
        }
    }

    @Test func hilbertNone() async throws {
        for order in [3, 4, 5, 6, 7, 8] {
            for form in HilbertForm.allCases {
                let instance = InstanceGenerator.hilbert(order: order, form: form)
                for scale in [1.0, 1e-6] {
                    let lp = scale == 1 ? instance.lp : CompiledLP(
                        a: instance.lp.a, c: instance.lp.c.map { $0 * scale }, c0: 0, sense: instance.lp.sense, xl: instance.lp.xl,
                        xu: instance.lp.xu, rl: instance.lp.rl, ru: instance.lp.ru)
                    for (name, s) in [("none", InteriorPoint(crossover: .none)), ("lite", InteriorPoint())] {
                        let a = try await s.solve(lp)
                        var dist = Double.nan
                        if let x = a.primal { dist = x.map { abs($0 - 1) }.max() ?? 0 }
                        print("PROBE hilbert order=\(order) \(form.rawValue) cscale=\(scale) dist=\(f(dist)) \(describe(name, lp, a, known: instance.objective * scale)) warnings=\(a.warnings)")
                    }
                }
            }
        }
    }
}
