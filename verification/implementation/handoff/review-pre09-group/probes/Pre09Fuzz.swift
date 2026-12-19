import Testing
import ZTronLPCore
import ZTronLPNumerics
@testable import ZTronLPSimplex

/// Review probe (PRE-09): random small LPs with one-sided rows, the whole pipeline by hand.
struct Pre09LCG {
    var s: UInt64
    mutating func next() -> UInt64 { s = s &* 6364136223846793005 &+ 1442695040888963407; return s >> 33 }
    mutating func int(_ r: ClosedRange<Int>) -> Int { r.lowerBound + Int(next() % UInt64(r.count)) }
    mutating func chance(_ p: Double) -> Bool { Double(next() % 10000) / 10000 < p }
}

func pre09RandomLP(_ seed: UInt64) -> CompiledLP {
    var g = Pre09LCG(s: seed &* 2654435761 &+ 7)
    let m = g.int(2...6), n = g.int(2...7)
    var entries: [(row: Int, col: Int, value: Double)] = []
    var rl: [Double] = [], ru: [Double] = []
    for i in 0..<m {
        var any = false
        for j in 0..<n where g.chance(0.45) {
            let v = Double(g.int(-3...3)); if v != 0 { entries.append((i, j, v)); any = true }
        }
        if !any { entries.append((i, g.int(0...(n - 1)), Double([1, -1, 2][g.int(0...2)]))) }
        let b = Double(g.int(-4...8))
        switch g.int(0...9) {
        case 0...5: rl.append(-.infinity); ru.append(b)
        case 6...7: rl.append(b - 6); ru.append(.infinity)
        case 8: rl.append(b - 3); ru.append(b)
        default: rl.append(b); ru.append(b)
        }
    }
    var c: [Double] = [], xl: [Double] = [], xu: [Double] = []
    for _ in 0..<n {
        c.append(Double(g.int(-3...3)))
        switch g.int(0...5) {
        case 0, 1: xl.append(0); xu.append(Double(g.int(1...6)))
        case 2: xl.append(0); xu.append(.infinity)
        case 3: xl.append(-Double(g.int(0...3))); xu.append(Double(g.int(0...4)))
        case 4: xl.append(-.infinity); xu.append(Double(g.int(0...4)))
        default: xl.append(Double(g.int(0...2))); xu.append(Double(g.int(3...5)))
        }
    }
    return CompiledLP(a: SparseCSC.fromTriplets(rows: m, cols: n, entries), c: c, xl: xl, xu: xu, rl: rl, ru: ru)
}


func pre09RandomLP2(_ seed: UInt64) -> CompiledLP {
    var g = Pre09LCG(s: seed &* 40503 &+ 99991)
    let m = g.int(2...7), n = g.int(2...7)
    let vals: [Double] = [0.1, -0.1, 0.7, -0.7, 1, -1, 3, -3, 1e-3, 2.5]
    var entries: [(row: Int, col: Int, value: Double)] = []
    var rl: [Double] = [], ru: [Double] = []
    for i in 0..<m {
        let singleton = g.chance(0.3)
        var any = false
        for j in 0..<n where (singleton ? !any && g.chance(0.5) : g.chance(0.45)) {
            entries.append((i, j, vals[g.int(0...(vals.count - 1))])); any = true
        }
        if !any { entries.append((i, g.int(0...(n - 1)), vals[g.int(0...(vals.count - 1))])) }
        let b = Double(g.int(-40...80)) / 10
        switch g.int(0...11) {
        case 0...5: rl.append(-.infinity); ru.append(b)
        case 6...7: rl.append(b - 0.3); ru.append(.infinity)
        case 8: rl.append(b - 3); ru.append(b)
        case 9: rl.append(b); ru.append(b)
        default: rl.append(-.infinity); ru.append(.infinity)
        }
    }
    var c: [Double] = [], xl: [Double] = [], xu: [Double] = []
    for _ in 0..<n {
        c.append(g.chance(0.25) ? 0 : Double(g.int(-30...30)) / 10)
        switch g.int(0...5) {
        case 0, 1: xl.append(0); xu.append(Double(g.int(1...60)) / 10)
        case 2: xl.append(0); xu.append(.infinity)
        case 3: xl.append(-Double(g.int(0...30)) / 10); xu.append(Double(g.int(0...40)) / 10)
        case 4: xl.append(-.infinity); xu.append(Double(g.int(0...40)) / 10)
        default: xl.append(Double(g.int(0...20)) / 10); xu.append(Double(g.int(21...50)) / 10)
        }
    }
    return CompiledLP(a: SparseCSC.fromTriplets(rows: m, cols: n, entries), c: c, xl: xl, xu: xu, rl: rl, ru: ru)
}

@Suite struct Pre09Fuzz {
    @Test(arguments: [0, 1, 2, 3])
    func fuzzTheWholePipeline(_ variant: Int) async throws {
        let ruleSets: [Presolve.Options.Rules] = [.all, .all, [.dominatedColumns], Presolve.Options.Rules.v01.union(.dominatedColumns)]
        let options = Presolve.Options(rules: ruleSets[variant])
        var p4Fired = 0, p4Problems = 0, optimal = 0, bad = 0, statusMismatch = 0, recorded = 0
        var lines: [String] = []
        for seed in UInt64(0)..<1500 {
            let lp = variant == 0 ? pre09RandomLP(seed) : pre09RandomLP2(seed)
            let truth = try await Simplex(.dual, presolve: false).solve(lp)
            let pre = Presolve.run(lp, options: options)
            let fired = pre.statistics.fired(.dominatedColumns)
            p4Fired += fired
            if fired > 0 { p4Problems += 1 }
            if pre.unboundedColumn != nil { recorded += 1 }
            for method in bothMethods {
                let whole = try await Simplex(method).solve(lp)
                let same: Bool
                switch (truth.status, whole.status) {
                case (.optimal, .optimal): same = abs((truth.objectiveValue ?? 0) - (whole.objectiveValue ?? 0)) <= 1e-7 * (1 + abs(truth.objectiveValue ?? 0))
                case (.infeasible, .infeasible), (.unbounded, .unbounded): same = true
                default: same = false
                }
                if !same {
                    statusMismatch += 1
                    lines.append("seed \(seed) \(method): truth \(truth.status) \(String(describing: truth.objectiveValue)) presolved \(whole.status) \(String(describing: whole.objectiveValue)) P4=\(fired)")
                }
            }
            guard case .optimal = truth.status else { continue }
            optimal += 1
            // By hand: the reduced problem solved without presolve, then everything expanded.
            var x: [Double], y: [Double], basis: Basis
            if case .solved = pre.outcome {
                x = pre.expandPrimal([]); y = pre.expandDual([]); basis = pre.expandBasis(Basis(status: [], basic: []), duals: [])
            } else if case .reduced = pre.outcome {
                let r = try await Simplex(.dual, presolve: false).solve(pre.reduced)
                guard case .optimal = r.status, let rx = r.primal, let ry = r.dual else {
                    lines.append("seed \(seed): reduced \(r.status)"); bad += 1; continue
                }
                x = pre.expandPrimal(rx); y = pre.expandDual(ry); basis = pre.expandBasis(r.basis, duals: ry)
            } else { lines.append("seed \(seed): presolve infeasible"); bad += 1; continue }
            var problems: [String] = []
            let d = lp.reducedCosts(forDuals: y)
            let tol = 1e-7
            for j in 0..<lp.n {
                if x[j] < lp.xl[j] - tol || x[j] > lp.xu[j] + tol { problems.append("x\(j)=\(x[j]) out of [\(lp.xl[j]), \(lp.xu[j])]") }
                let atL = abs(x[j] - lp.xl[j]) <= tol, atU = abs(x[j] - lp.xu[j]) <= tol
                if d[j] > tol && !atL { problems.append("d\(j)=\(d[j]) > 0 off lower, x=\(x[j])") }
                if d[j] < -tol && !atU { problems.append("d\(j)=\(d[j]) < 0 off upper, x=\(x[j])") }
                switch basis.status[j] {
                case .atLower: if !atL { problems.append("col \(j) atLower at x=\(x[j]) xl=\(lp.xl[j])") }
                case .atUpper: if !atU { problems.append("col \(j) atUpper at x=\(x[j]) xu=\(lp.xu[j])") }
                case .fixed: if !(atL && atU) { problems.append("col \(j) fixed at x=\(x[j])") }
                case .basic: if abs(d[j]) > tol { problems.append("col \(j) basic with d=\(d[j])") }
                case .free: break
                }
            }
            for i in 0..<lp.m {
                var act = 0.0
                for j in 0..<lp.n { for p in lp.a.range(ofColumn: j) where Int(lp.a.rowIndex[p]) == i { act += lp.a.values[p] * x[j] } }
                if act < lp.rl[i] - tol || act > lp.ru[i] + tol { problems.append("row \(i) act \(act) out of [\(lp.rl[i]), \(lp.ru[i])]") }
                let atL = abs(act - lp.rl[i]) <= tol, atU = abs(act - lp.ru[i]) <= tol
                if y[i] > tol && !atL { problems.append("y\(i)=\(y[i]) > 0 off rl, act=\(act)") }
                if y[i] < -tol && !atU { problems.append("y\(i)=\(y[i]) < 0 off ru, act=\(act)") }
                switch basis.status[lp.n + i] {
                case .atLower: if !atL { problems.append("logical \(i) atLower act=\(act)") }
                case .atUpper: if !atU { problems.append("logical \(i) atUpper act=\(act)") }
                case .fixed: if !(atL && atU) { problems.append("logical \(i) fixed act=\(act)") }
                case .basic: if abs(y[i]) > tol { problems.append("logical \(i) basic with y=\(y[i])") }
                case .free: break
                }
            }
            let basic = basis.status.filter { $0 == .basic }.count
            if basic != lp.m { problems.append("\(basic) basic for \(lp.m) rows") }
            let obj = lp.internalObjective(at: x)
            if abs(obj - (truth.objectiveValue ?? 0)) > 1e-7 * (1 + abs(obj)) { problems.append("objective \(obj) vs \(String(describing: truth.objectiveValue))") }
            if !problems.isEmpty {
                bad += 1
                let st = pre.statistics
                let kinds = "fixed \(st.fired(.fixedColumns)) single \(st.fired(.singletonRows)) P2 \(st.fired(.redundantRows)) P3 \(st.fired(.forcingRows)) P4 \(st.fired(.dominatedColumns)) emptyR \(st.fired(.emptyRows)) emptyC \(st.fired(.emptyColumns))"
                lines.append("seed \(seed) P4=\(fired): \(problems.joined(separator: " | ")) || steps: \(kinds)")
            }
        }
        print("FUZZ variant \(variant) optimal=\(optimal) P4 firings=\(p4Fired) on \(p4Problems) problems; recorded=\(recorded); bad=\(bad); statusMismatch=\(statusMismatch)")
        for l in lines.prefix(25) { print("FUZZ v\(variant) " + l) }
    }
}
