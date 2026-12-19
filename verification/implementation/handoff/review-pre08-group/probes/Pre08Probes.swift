// Probes of the closing review of PRE-08 (throwaway; lives only in the private copy).
import Foundation
import Testing
import ZTronLPCore
import ZTronLPNumerics
import ZTronLPTestSupport
@testable import ZTronLPCore

private func hx(_ x: Double) -> String { x.isInfinite ? (x > 0 ? "inf" : "-inf") : (x.isNaN ? "nan" : String(format: "%a", x)) }
private let probeDir = "/private/tmp/claude-501/s/917492272677/scratchpad/review-pre08/probes/"
private func pow2(_ k: Int) -> Double { Double(sign: .plus, exponent: k, significand: 1) }

private func factorable(_ basis: Basis, of lp: CompiledLP) -> Bool {
    guard basis.basic.count == lp.m else { return false }
    if lp.m == 0 { return true }
    var factorization = DenseLUBasis()
    do { try factorization.refactor(basic: basis.basic, lp: lp); return true } catch { return false }
}

private func dualObjectiveP(_ lp: CompiledLP, _ y: [Double]) -> Double {
    let d = lp.reducedCosts(forDuals: y)
    var total = 0.0
    for i in 0..<lp.m where abs(y[i]) > 1e-9 { total += y[i] * (y[i] > 0 ? lp.rl[i] : lp.ru[i]) }
    for j in 0..<lp.n where abs(d[j]) > 1e-9 { total += d[j] * (d[j] > 0 ? lp.xl[j] : lp.xu[j]) }
    return total
}

struct Pre08Probes {
    // MARK: E (PRE-08.6): the rounding direction of the sum of the two parts of E

    /// Row (b) of `theSumsOwnRoundingCountsInTheForcingTest` with a fixed column f (0.1 at
    /// 10·2^k: the product is 2^k, its remainder goes into `ruRounding`) and a column q with
    /// the coefficient s, in [0, 1].
    static func eRow(k: Int, s: Double) -> CompiledLP {
        let v = 10.0 * pow2(k)
        return denseLP(
            rows: [[0x1p49, 0x1.0000000000001p-10, 0x1.0000000000001p-5, -(0x1p-5 + 0x1p-10), 0.1, s]],
            rl: [-inf], ru: [0x1p49 + pow2(k)], c: [0, 0, 0, 0, 0, 0], xl: [1, 1, 1, 0, v, 0], xu: [2, 2, 2, 1, v, 1])
    }

    static func eWorkspace(k: Int, s: Double) -> PresolveWorkspace {
        var ws = PresolveWorkspace(
            eRow(k: k, s: s), tolerances: .default, mode: .full, options: .init(rules: [.fixedColumns, .forcingRows]))
        _ = ws.fixedColumns()
        return ws
    }

    @Test func probeESearch() {
        var out = ""
        for k in 0..<12 {
            let ws = Self.eWorkspace(k: k, s: 1)
            let b = ws.ruRounding[0]
            let s = ws.activity.minFiniteError[0]
            let t = b + s
            var c = t / 1e-10
            for _ in 0..<64 { c = c.nextDown }
            var found: Double? = nil
            for _ in 0..<128 {
                if 1e-10 * c == t { found = c; break }
                c = c.nextUp
            }
            out += "k=\(k) ru=\(hx(ws.ru[0])) L=(\(hx(ws.activity.minFinite[0])),\(hx(ws.activity.minFiniteLow[0]))) B=\(hx(b)) S=\(hx(s)) fl(B+S)=\(hx(t)) s=\(found.map(hx) ?? "none")\n"
            guard let coefficient = found else { continue }
            let ws2 = Self.eWorkspace(k: k, s: coefficient)
            let allowed = ws2.forcingAllowances(row: 0, atMinimum: true)
            out += "   B=\(hx(ws2.ruRounding[0])) S=\(hx(ws2.activity.minFiniteError[0])) E=\(hx(ws2.forcingBoundRounding(row: 0, atMinimum: true))) rho=\(hx(allowed.range)) sigma=\(hx(allowed.rounding)) L=(\(hx(ws2.activity.minFinite[0])),\(hx(ws2.activity.minFiniteLow[0]))) ru=\(hx(ws2.ru[0])) side=\(String(describing: ws2.forcingSide(row: 0)))\n"
        }
        try? out.write(toFile: probeDir + "e_search.out", atomically: true, encoding: .utf8)
    }

    /// The row of `theDistanceAndTheRoundingOfTheBoundAreJudgedTogether` with the coefficient s on its last column.
    static func reachWorkspace(s: Double) -> PresolveWorkspace {
        let lp = denseLP(
            rows: [[1, 0.1, 0.2, s]], rl: [-inf], ru: [0.3], c: [0, 1, 1, 1], xl: [0x1p-56, 1, 1, 0], xu: [0x1p-56, 5, 5, 1])
        var ws = PresolveWorkspace(lp, tolerances: .default, mode: .full, options: .init(rules: Presolve.Options.Rules.v01.union(.forcingRows)))
        _ = ws.fixedColumns()
        return ws
    }

    @Test func probeReachSearch() {
        let ws = Self.reachWorkspace(s: 3.5e-7)
        let seen = abs((ws.activity.minFinite[0] - ws.ru[0]) + ws.activity.minFiniteLow[0])
        let unseen = ws.forcingBoundRounding(row: 0, atMinimum: true)
        let t = seen + unseen
        var c = t / 1e-10
        for _ in 0..<64 { c = c.nextDown }
        var found: Double? = nil
        for _ in 0..<128 {
            if 1e-10 * c == t { found = c; break }
            c = c.nextUp
        }
        var out = "seen=\(hx(seen)) unseen=\(hx(unseen)) ruRounding=\(hx(ws.ruRounding[0])) sumErr=\(hx(ws.activity.minFiniteError[0])) fl(seen+unseen)=\(hx(t)) s=\(found.map(hx) ?? "none") L=(\(hx(ws.activity.minFinite[0])),\(hx(ws.activity.minFiniteLow[0]))) ru=\(hx(ws.ru[0]))\n"
        if let s = found {
            let ws2 = Self.reachWorkspace(s: s)
            let allowed = ws2.forcingAllowances(row: 0, atMinimum: true)
            out += "rho=\(hx(allowed.range)) sigma=\(hx(allowed.rounding)) side=\(String(describing: ws2.forcingSide(row: 0))) sideWithNextDownS=\(String(describing: Self.reachWorkspace(s: s.nextDown).forcingSide(row: 0))) sideWithLargerS=\(String(describing: Self.reachWorkspace(s: s.nextUp.nextUp.nextUp).forcingSide(row: 0)))\n"
        }
        // The mirror of the first case of `aBoundRoundedBySubstitutionForcesNothingBelowItsRounding`, at the lower side.
        let lower = denseLP(rows: [[3, 1, 1e-18]], rl: [0.1 + 0.2], ru: [inf], c: [0, 0, 1], xl: [0.1, -1, -1], xu: [0.1, 0, 0])
        var wl = PresolveWorkspace(lower, tolerances: .default, mode: .full, options: .init(rules: Presolve.Options.Rules.v01.union(.forcingRows)))
        _ = wl.fixedColumns()
        out += "lower: rl=\(hx(wl.rl[0])) U=\(hx(wl.maxActivity(row: 0))) rlRounding=\(hx(wl.rlRounding[0])) ruRounding=\(hx(wl.ruRounding[0])) E=\(hx(wl.forcingBoundRounding(row: 0, atMinimum: false))) side=\(String(describing: wl.forcingSide(row: 0)))\n"
        try? out.write(toFile: probeDir + "reach_search.out", atomically: true, encoding: .utf8)
    }

    /// A: what the rule gives up by design. A slack of 9e-11 on `x + y ≤ 1000 + 9e-11` is within σ and ρ.
    @Test func probeDesignedLoss() {
        let ru0 = 1000 + 9e-11
        let slack = ru0 - 1000
        var out = "ru0=\(hx(ru0)) slack=\(slack)\n"
        // min −v:  x + y ≤ ru0,  v − 1e12·y ≤ 0;  x in [1000, 2000], y in [0, 1], v in [0, 100].
        let lp = denseLP(rows: [[1, 1, 0], [0, -1e12, 1]], rl: [-inf, -inf], ru: [ru0, 0], c: [0, 0, -1], xl: [1000, 0, 0], xu: [2000, 1, 100])
        let ws = PresolveWorkspace(lp, tolerances: .default, mode: .full, options: .init())
        let allowed = ws.forcingAllowances(row: 0, atMinimum: true)
        out += "sigma=\(allowed.rounding) rho=\(allowed.range) side=\(String(describing: ws.forcingSide(row: 0)))\n"
        let pre = Presolve.run(lp)
        let x = pre.outcome == .solved ? pre.expandPrimal([]) : []
        out += "outcome=\(pre.outcome) x=\(x) objective=\(x.isEmpty ? .nan : lp.internalObjective(at: x)) fired=\(pre.statistics.fired(.forcingRows))\n"
        let better: [Double] = [1000, slack, 90]
        out += "better point \(better): violation=\(lp.maxViolation(at: better)) objective=\(lp.internalObjective(at: better))\n"
        // The same with a row that needs the slack: 1e12·y − v ≥ 50.
        let needs = denseLP(rows: [[1, 1, 0], [0, 1e12, -1]], rl: [-inf, 50], ru: [ru0, inf], c: [0, 0, 1], xl: [1000, 0, 0], xu: [2000, 1, 100])
        let verdict = Presolve.run(needs)
        let feasible: [Double] = [1000, slack, 40]
        out += "needs: outcome=\(verdict.outcome); feasible point \(feasible): violation=\(needs.maxViolation(at: feasible))\n"
        // The missed side: x + y ≤ 1000 − 9e-11 is infeasible by 9e-11 and is forced.
        let missed = denseLP(rows: [[1, 1]], rl: [-inf], ru: [1000 - 9e-11], c: [1, 1], xl: [1000, 0], xu: [2000, 1])
        let m = Presolve.run(missed)
        out += "missed: outcome=\(m.outcome) fired=\(m.statistics.fired(.forcingRows)) x=\(m.outcome == .solved ? m.expandPrimal([]) : []) violation=\(m.outcome == .solved ? missed.maxViolation(at: m.expandPrimal([])).rows : .nan)\n"
        // A slack above the feasibility tolerance behind equal high parts: 2^40·x + y ≤ 2^40 + 2^-13·k
        let big = denseLP(rows: [[0x1p40, 0x1p40 + 0x1p-12]], rl: [-inf], ru: [0x1p41], c: [0, 0], xl: [1, 1 - 0x1p-52], xu: [2, 2])
        let wb = PresolveWorkspace(big, tolerances: .default, mode: .full, options: .init(rules: [.forcingRows]))
        let ab = wb.forcingAllowances(row: 0, atMinimum: true)
        out += "big: L=(\(hx(wb.activity.minFinite[0])),\(hx(wb.activity.minFiniteLow[0]))) ru=\(hx(wb.ru[0])) d=\((wb.activity.minFinite[0] - wb.ru[0]) + wb.activity.minFiniteLow[0]) sigma=\(ab.rounding) rho=\(ab.range) side=\(String(describing: wb.forcingSide(row: 0)))\n"
        try? out.write(toFile: probeDir + "a_designed_loss.out", atomically: true, encoding: .utf8)
    }

    // MARK: H: mode .boundsOnly

    @Test func probeBoundsOnly() {
        let lp = denseLP(
            rows: [[1, 1, 0], [1, 2, 1]], rl: [-inf, 7], ru: [3, inf], c: [1, 10, 100], xl: [1, 2, 0], xu: [3, 5, 10])
        let pre = Presolve.run(lp, mode: .boundsOnly)
        let full = Presolve.run(lp)
        var out = "boundsOnly identity=\(pre.isIdentityMapping) fired=\(pre.statistics.fired(.forcingRows)) xl=\(pre.reduced.xl) xu=\(pre.reduced.xu) rl=\(pre.reduced.rl) ru=\(pre.reduced.ru) beyond=\(pre.usedRulesBeyondV01)\n"
        out += "full fired=\(full.statistics.fired(.forcingRows)) n=\(full.reduced.n) m=\(full.reduced.m)\n"
        // The 60 random problems of the invariant suite: how often P3 fires.
        var fired = 0
        var instances = 0
        for seed in 0..<60 {
            let lp = RandomProblems.everyShape(rows: 3 + seed % 7, columns: 4 + seed % 9, seed: UInt64(seed) &* 31 &+ 5)
            let f = Presolve.run(lp).statistics.fired(.forcingRows)
            fired += f
            if f > 0 { instances += 1 }
        }
        out += "random60 forcing firings=\(fired) on \(instances) instances\n"
        try? out.write(toFile: probeDir + "h_boundsonly.out", atomically: true, encoding: .utf8)
    }

    // MARK: F: what the rule declines (dumps for exact arithmetic in Python)

    static func dump(_ ws: PresolveWorkspace, id: String, pass: Int, into out: inout String) {
        let aT = ws.lp.aT
        for i in 0..<ws.lp.m where ws.rowActive[i] && ws.rowCount[i] >= 2 {
            let side = ws.forcingSide(row: i)
            let verdict = side == .upper ? "U" : (side == .lower ? "L" : "N")
            out += "R \(id) \(pass) \(i) \(verdict) \(hx(ws.lp.rl[i])) \(hx(ws.lp.ru[i])) \(hx(ws.rl[i])) \(hx(ws.ru[i])) \(hx(ws.rlRounding[i])) \(hx(ws.ruRounding[i])) \(hx(ws.activity.minFiniteError[i])) \(hx(ws.activity.maxFiniteError[i])) \(hx(ws.activity.minActivity(i))) \(hx(ws.activity.minFiniteLow[i])) \(hx(ws.activity.maxActivity(i))) \(hx(ws.activity.maxFiniteLow[i])) \(hx(ws.removalTolerance(row: i)))\n"
            for p in aT.range(ofColumn: i) {
                let j = Int(aT.rowIndex[p])
                out += "E \(hx(aT.values[p])) \(ws.columnActive[j] ? 1 : 0) \(hx(ws.xl[j])) \(hx(ws.xu[j])) \(hx(ws.removedValue[j]))\n"
            }
        }
    }

    /// The passes of `runPasses`, with a dump of every row P3 is about to judge.
    static func passes(_ lp: CompiledLP, rules: Presolve.Options.Rules = .all, id: String, into out: inout String) -> Int {
        var ws = PresolveWorkspace(lp, tolerances: .default, mode: .full, options: .init(rules: rules))
        ws.changed = true
        var pass = 0
        while ws.changed && pass < 20 {
            ws.changed = false
            pass += 1
            if ws.fixedColumns() != nil { return -1 }
            if ws.activityInfeasibility() != nil { return -1 }
            ws.redundantRows()
            dump(ws, id: id, pass: pass, into: &out)
            ws.forcingRows()
            ws.singletonRows()
            if ws.emptyRows() != nil { return -1 }
            if ws.emptyColumns() != nil { return -1 }
        }
        dump(ws, id: id, pass: 99, into: &out)
        return ws.statistics.fired(.forcingRows)
    }

    static func plantingBase(_ seed: UInt64) -> ConstructedInstance {
        var options = ConstructedOptions()
        options.degenerate = seed % 5 == 1
        options.freeColumns = seed % 5 == 2
        options.rangeRows = seed % 5 == 3
        options.maximize = seed % 5 == 4
        return InstanceGenerator.constructedOptimum(
            rows: 8 + Int(seed % 9), columns: 20 + Int(seed % 13), seed: 7_000 + seed, options: options)
    }

    static let forcingInstances: [PlantedInstance] = {
        var instances: [PlantedInstance] = []
        var seed: UInt64 = 0
        while instances.count < 100 && seed < 1_000 {
            let base = plantingBase(seed)
            let onABound = (0..<base.lp.n).filter {
                base.lp.xl[$0] < base.lp.xu[$0] && (base.primal[$0] == base.lp.xl[$0] || base.primal[$0] == base.lp.xu[$0])
            }.count
            let rows = Swift.min(6, onABound / 4)
            if rows >= 1 { instances.append(InstanceGenerator.planted(base, rows: rows, seed: seed, kinds: [.forcing])) }
            seed += 1
        }
        return instances
    }()

    @Test func probeFPlantedDump() {
        guard ProcessInfo.processInfo.environment["PRE08_DUMP"] != nil else { return }
        var out = ""
        var firings = 0
        for (k, instance) in Self.forcingInstances.enumerated() {
            let f = Self.passes(instance.lp, id: "planted\(k)", into: &out)
            if f > 0 { firings += f }
        }
        out += "S planted firings \(firings)\n"
        try? out.write(toFile: probeDir + "f_planted\(ProcessInfo.processInfo.environment["PRE08_MUTANT"].map { "_" + $0 } ?? "").dump", atomically: true, encoding: .utf8)
    }

    /// Rows a user writes in decimals that are forcing as written: the upper bound is the
    /// decimal sum of the terms at the attaining bounds, rounded once to a double.
    @Test func probeFDecimalDump() {
        guard ProcessInfo.processInfo.environment["PRE08_DUMP"] != nil else { return }
        var out = ""
        // (name, exponent range of the coefficients, number of fixed columns)
        let families: [(String, ClosedRange<Int>, Int)] = [
            ("narrow0", -1...1, 0), ("narrow1", -1...1, 1), ("wide0", -3...3, 0), ("wide1", -3...3, 1),
            ("verywide0", -6...6, 0), ("verywide1", -6...6, 1), ("large0", 3...6, 0), ("large1", 3...6, 1),
        ]
        for (name, exponents, fixedCount) in families {
            var rng = SeededGenerator(seed: 4242)
            for instance in 0..<2000 {
                let active = Int.random(in: 2...5, using: &rng)
                let n = active + fixedCount
                var a: [Double] = []
                var xl: [Double] = []
                var xu: [Double] = []
                var sum = Decimal(0)
                for j in 0..<n {
                    let mantissa = Int.random(in: 1...999, using: &rng)
                    let exponent = Int.random(in: exponents, using: &rng)
                    let negative = Bool.random(using: &rng)
                    let text = "\(negative ? "-" : "")\(mantissa)e\(exponent)"
                    let coefficient = Decimal(string: text)!
                    a.append(Double(text)!)
                    let boundText = Int.random(in: 0...9, using: &rng) < 3 ? "0" : "\(Int.random(in: 1...999, using: &rng))e\(Int.random(in: -2...0, using: &rng))"
                    let bound = Decimal(string: boundText)!
                    let b = Double(boundText)!
                    let width = Double(Int.random(in: 1...20, using: &rng))
                    if j >= active {
                        xl.append(b); xu.append(b)
                    } else if negative {
                        xl.append(b - width); xu.append(b)       // a < 0 meets the upper bound in L
                    } else {
                        xl.append(b); xu.append(b + width)
                    }
                    sum += coefficient * bound
                }
                let ru = Double("\(sum)")!
                let lp = denseLP(rows: [a], rl: [-inf], ru: [ru], c: [Double](repeating: 0, count: n), xl: xl, xu: xu)
                _ = Self.passes(lp, rules: [.fixedColumns, .forcingRows], id: "\(name)-\(instance)", into: &out)
            }
        }
        try? out.write(toFile: probeDir + "f_decimal\(ProcessInfo.processInfo.environment["PRE08_MUTANT"].map { "_" + $0 } ?? "").dump", atomically: true, encoding: .utf8)
    }

    // MARK: B, C, D: the postsolved pair and basis on problems the presolve solves whole

    static func solvedFuzz(count: Int, rules: Presolve.Options.Rules) -> String {
        var out = ""
        var solved = 0, withForcing = 0, nonzeroForcingDuals = 0, bad = 0, chained = 0
        for seed in 0..<count {
            var rng = SeededGenerator(seed: UInt64(seed) &* 7919 &+ 3)
            let n = Int.random(in: 2...6, using: &rng)
            var xl = (0..<n).map { _ in Double(Int.random(in: -2...2, using: &rng)) }
            var xu = xl.map { $0 + Double(Int.random(in: 1...3, using: &rng)) }
            for j in 0..<n where Int.random(in: 0...9, using: &rng) == 0 { xu[j] = xl[j] }
            let c = (0..<n).map { _ in Double(Int.random(in: -3...3, using: &rng)) }
            let modelXl = xl, modelXu = xu
            var rows: [[Double]] = []
            var rl: [Double] = []
            var ru: [Double] = []
            // Singleton rows first: they move the effective bounds the forcing rows are built on.
            for _ in 0..<Int.random(in: 0...2, using: &rng) {
                let j = Int.random(in: 0..<n, using: &rng)
                guard xl[j] < xu[j] else { continue }
                let a = Double([-3, -2, -1, 1, 2, 3].randomElement(using: &rng)!)
                var row = [Double](repeating: 0, count: n)
                row[j] = a
                let v = xl[j] + Double(Int.random(in: 0...Int(xu[j] - xl[j]), using: &rng))
                switch Int.random(in: 0...2, using: &rng) {
                case 0:                                   // x ≥ v
                    rl.append(a > 0 ? a * v : -inf); ru.append(a > 0 ? inf : a * v); xl[j] = Swift.max(xl[j], v)
                case 1:                                   // x ≤ v
                    rl.append(a > 0 ? -inf : a * v); ru.append(a > 0 ? a * v : inf); xu[j] = Swift.min(xu[j], v)
                default:                                  // x = v
                    rl.append(a * v); ru.append(a * v); xl[j] = v; xu[j] = v
                }
                rows.append(row)
            }
            for _ in 0..<Int.random(in: 1...4, using: &rng) {
                var row = [Double](repeating: 0, count: n)
                var least = 0.0, most = 0.0
                for j in 0..<n where Int.random(in: 0...9, using: &rng) < 6 {
                    let a = Double([-3, -2, -1, 1, 2, 3].randomElement(using: &rng)!)
                    row[j] = a
                    least += a > 0 ? a * xl[j] : a * xu[j]
                    most += a > 0 ? a * xu[j] : a * xl[j]
                }
                rows.append(row)
                switch Int.random(in: 0...6, using: &rng) {
                case 0: rl.append(-inf); ru.append(least)                 // forcing at upper
                case 1: rl.append(most); ru.append(inf)                   // forcing at lower
                case 2: rl.append(least); ru.append(least)                // an equation, forcing
                case 3: rl.append(most); ru.append(most)
                case 4: rl.append(least - 1); ru.append(least)            // a range, forcing at upper
                case 5: rl.append(least); ru.append(most)                 // redundant
                default: rl.append(most); ru.append(most + 2)             // a range, forcing at lower
                }
            }
            let lp = denseLP(rows: rows, rl: rl, ru: ru, c: c, xl: modelXl, xu: modelXu)
            var ws = PresolveWorkspace(lp, tolerances: .default, mode: .full, options: .init(rules: rules))
            guard ws.runPasses(stop: { false }) == nil else { continue }
            let pre = ws.assemble()
            guard pre.outcome == .solved, pre.unboundedColumn == nil else { continue }
            solved += 1
            var forcingSteps = 0
            for step in ws.steps { if case .forcingRow = step { forcingSteps += 1 } }
            if forcingSteps > 0 { withForcing += 1 }
            if forcingSteps > 1 { chained += 1 }
            let x = pre.expandPrimal([])
            let y = pre.expandDual([])
            for step in ws.steps { if case .forcingRow(let row, _, _) = step, y[row] != 0 { nonzeroForcingDuals += 1 } }
            var problems: [String] = []
            let violation = optimalityViolation(lp, x: x, y: y)
            if !(violation <= 1e-9) { problems.append("pair violation \(violation)") }
            let objective = lp.internalObjective(at: x)
            let dualValue = dualObjectiveP(lp, y) + lp.c0
            if !(abs(dualValue - objective) <= 1e-9 * (1 + abs(objective))) { problems.append("objective \(objective) dual \(dualValue)") }
            let d = lp.reducedCosts(forDuals: y)
            let activity = lp.rowActivity(x)
            let empty = Basis(status: [], basic: [])
            for (label, basis, dual) in [("duals", pre.expandBasis(empty, duals: []), true), ("statuses", pre.expandBasis(empty), false)] {
                if basis.status.filter({ $0 == .basic }).count != lp.m { problems.append("\(label): basic count"); continue }
                if !factorable(basis, of: lp) { problems.append("\(label): singular") }
                for j in 0..<lp.n {
                    switch basis.status[j] {
                    case .atLower:
                        if x[j] != lp.xl[j] { problems.append("\(label): column \(j) atLower off its bound") }
                        if dual && d[j] < -1e-9 { problems.append("\(label): column \(j) atLower d=\(d[j])") }
                    case .atUpper:
                        if x[j] != lp.xu[j] { problems.append("\(label): column \(j) atUpper off its bound") }
                        if dual && d[j] > 1e-9 { problems.append("\(label): column \(j) atUpper d=\(d[j])") }
                    case .fixed:
                        if lp.xl[j] != lp.xu[j] { problems.append("\(label): column \(j) fixed but not fixed in the model") }
                    case .basic:
                        if dual && abs(d[j]) > 1e-9 { problems.append("\(label): column \(j) basic d=\(d[j])") }
                    default: problems.append("\(label): column \(j) status \(basis.status[j])")
                    }
                }
                for i in 0..<lp.m {
                    switch basis.status[lp.n + i] {
                    case .basic:
                        if dual && abs(y[i]) > 1e-9 { problems.append("\(label): logical \(i) basic y=\(y[i])") }
                    case .atLower:
                        if abs(activity[i] - lp.rl[i]) > 1e-9 { problems.append("\(label): logical \(i) atLower off") }
                        if dual && y[i] < -1e-9 { problems.append("\(label): logical \(i) atLower y=\(y[i])") }
                    case .atUpper:
                        if abs(activity[i] - lp.ru[i]) > 1e-9 { problems.append("\(label): logical \(i) atUpper off") }
                        if dual && y[i] > 1e-9 { problems.append("\(label): logical \(i) atUpper y=\(y[i])") }
                    case .fixed:
                        if lp.rl[i] != lp.ru[i] || abs(activity[i] - lp.rl[i]) > 1e-9 { problems.append("\(label): logical \(i) fixed wrongly") }
                    default: problems.append("\(label): logical \(i) status")
                    }
                }
            }
            if !problems.isEmpty {
                bad += 1
                if bad <= 12 {
                    out += "BAD seed \(seed): \(problems.prefix(4))\n  rows=\(rows) rl=\(rl) ru=\(ru) c=\(c) xl=\(modelXl) xu=\(modelXu)\n  x=\(x) y=\(y) steps=\(ws.steps)\n"
                }
            }
        }
        out += "solvedFuzz rules=\(rules.rawValue): \(count) generated, \(solved) solved whole, \(withForcing) with a forcing row, \(chained) with two or more, \(nonzeroForcingDuals) nonzero forcing duals, \(bad) bad\n"
        return out
    }

    @Test func probeSolvedFuzz() {
        var out = Self.solvedFuzz(count: 20000, rules: .all)
        out += Self.solvedFuzz(count: 20000, rules: Presolve.Options.Rules.v01.union(.forcingRows))
        out += Self.solvedFuzz(count: 20000, rules: [.forcingRows, .singletonRows, .emptyRows, .emptyColumns])
        try? out.write(toFile: probeDir + "bcd_solved_fuzz.out", atomically: true, encoding: .utf8)
    }
}

/// Proposed tests that pass on the code as it stands and kill a named mutant.
struct Pre08Kill {
    /// Kills "E not rounded up" (`forcingBoundRounding`: the plain sum of the two parts).
    /// Row (b) of `theSumsOwnRoundingCountsInTheForcingTest` with `+ 0.1·f + s·q`, f fixed at
    /// 10, q in [0, 1], ru = 2⁴⁹ + 1: the substitution leaves ru = 2⁴⁹ and its remainder
    /// 2⁻⁵⁴ in `ruRounding`; the sum's allowance is 2⁻⁵⁷(1 + 2⁻⁵) to two units. Their exact
    /// sum is 0x1.21p-54 + 2⁻¹⁰⁸, which rounds down to 0x1.21p-54, and s is chosen so that
    /// ρ = fl(1e-10·s) is that double: E must be the next double up, above ρ.
    @Test func theTwoPartsOfEAreAddedRoundedUp() {
        let s = 0x1.5070b632p-21
        #expect(1e-10 * s == 0x1.21p-54)
        let ws = Pre08Probes.eWorkspace(k: 0, s: s)
        #expect(ws.ru == [0x1p49] && ws.ruRounding == [0x1p-54])
        #expect(ws.activity.minFinite == [0x1p49] && ws.activity.minFiniteLow == [0])
        #expect(ws.activity.minFiniteError == [0x1.0800000000002p-57])
        #expect(ws.forcingAllowances(row: 0, atMinimum: true).range == 0x1.21p-54)
        #expect(ws.forcingBoundRounding(row: 0, atMinimum: true) == 0x1.2100000000001p-54)
        #expect(ws.forcingSide(row: 0) == nil)
    }

    /// Kills "|d| + E not rounded up" (`isRounding`: `reach` as the plain sum). The row of
    /// `theDistanceAndTheRoundingOfTheBoundAreJudgedTogether` with s = 0x1.bf08ebp-22 on its
    /// last column: |d| = 2⁻⁵⁵ (the low part), E = 2⁻⁵⁶ (`ruRounding`), and ρ = fl(1e-10·s)
    /// is their sum 0x1.8p-55. The rule takes the sum one double up: not forcing. Three
    /// doubles further up in s it is.
    @Test func theDistanceAndWhatIsNotSeenOfItAreAddedRoundedUp() {
        let s = 0x1.bf08ebp-22
        #expect(1e-10 * s == 0x1.8p-55)
        let ws = Pre08Probes.reachWorkspace(s: s)
        #expect(ws.ruRounding == [0x1p-56] && ws.activity.minFiniteError == [0])
        #expect((ws.activity.minFinite[0] - ws.ru[0]) + ws.activity.minFiniteLow[0] == 0x1p-55)
        #expect(ws.forcingAllowances(row: 0, atMinimum: true).range == 0x1.8p-55)
        #expect(ws.forcingSide(row: 0) == nil)
        #expect(Pre08Probes.reachWorkspace(s: s.nextUp.nextUp.nextUp).forcingSide(row: 0) == .upper)
    }

    /// Kills "the lower side reads `ruRounding`" (`forcingBoundRounding`). The mirror of the
    /// first row of `aBoundRoundedBySubstitutionForcesNothingBelowItsRounding`:
    /// `3z + x + 1e-18·w ≥ 0.1 + 0.2`, z fixed at 0.1, x and w in [−1, 0]. rl is left 0 with
    /// 2⁻⁵⁵ of rounding, ru is +∞ and has none; U = 0 meets rl, and the row is not forcing.
    @Test func theLowerSideReadsTheRoundingOfTheLowerBound() {
        let lp = denseLP(rows: [[3, 1, 1e-18]], rl: [0.1 + 0.2], ru: [inf], c: [0, 0, 1], xl: [0.1, -1, -1], xu: [0.1, 0, 0])
        var ws = PresolveWorkspace(
            lp, tolerances: .default, mode: .full, options: .init(rules: Presolve.Options.Rules.v01.union(.forcingRows)))
        #expect(ws.fixedColumns() == nil && ws.rl == [0] && ws.maxActivity(row: 0) == 0)
        #expect(ws.rlRounding == [0x1p-55] && ws.ruRounding == [0])
        #expect(ws.forcingBoundRounding(row: 0, atMinimum: false) == 0x1p-55)
        #expect(ws.forcingSide(row: 0) == nil)
    }

    /// Kills "ρ without max(1, |b_j|)" (`forcingAllowances`: the smallest |a_ij| alone).
    /// `x + y ≤ 2000 + 1e-9` with x and y in [1000, 2000]: the slack 1e-9 is within
    /// σ = 1e-12·2000 = 2e-9 and within ρ = 1e-10·1·1000 = 1e-7 (a range of 1e-12 of each
    /// column's bound), and above 1e-10·1.
    @Test func theRangeIsRelativeToTheBoundAColumnIsFixedAt() {
        let lp = denseLP(rows: [[1, 1]], rl: [-inf], ru: [2000 + 1e-9], c: [1, 1], xl: [1000, 1000], xu: [2000, 2000])
        let ws = PresolveWorkspace(lp, tolerances: .default, mode: .full, options: .init(rules: [.forcingRows]))
        let allowed = ws.forcingAllowances(row: 0, atMinimum: true)
        #expect(allowed.range == 1e-10 * 1000 && allowed.rounding == 1e-12 * (2000 + 1e-9))
        #expect(ws.forcingSide(row: 0) == .upper)
    }

    /// Kills "σ from the row bound alone" (`forcingAllowances`: the contributions left out).
    /// `x − y ≤ 1e-9` with x in [1000, 2000] and y in [0, 1000]: L = 0, the terms cancel, and
    /// the slack 1e-9 is 5e-13 of the 2000 the row sums (σ = 2e-9; 1e-12·|ru| is 1e-21).
    @Test func theRoundingOfARowWhoseTermsCancelIsMeasuredByTheTerms() {
        let lp = denseLP(rows: [[1, -1]], rl: [-inf], ru: [1e-9], c: [1, -1], xl: [1000, 0], xu: [2000, 1000])
        let ws = PresolveWorkspace(lp, tolerances: .default, mode: .full, options: .init(rules: [.forcingRows]))
        let allowed = ws.forcingAllowances(row: 0, atMinimum: true)
        #expect(ws.minActivity(row: 0) == 0 && allowed.rounding == 1e-12 * 2000 && allowed.range == 1e-10 * 1000)
        #expect(ws.forcingSide(row: 0) == .upper)
    }

    /// Kills "(entries) instead of (entries + 1)" in `singletonClaim`'s threshold. c = 1 and
    /// one entry with a·y = 1 − 3·2⁻⁵²: the reduced cost is 3·2⁻⁵² exactly, the threshold
    /// 2·ulp(1)·(2 − 3·2⁻⁵²) = 8.9e-16 is above it and 1·ulp(1)·(…) = 4.4e-16 is below.
    @Test func theClaimCountsTheCostAmongTheTermsOfItsSum() {
        let one = Presolve.identity(denseLP(rows: [[1]], rl: [-inf], ru: [inf], c: [1], xl: [0], xu: [1]))
        let claim = one.singletonClaim(column: 0, tightenedLower: true, tightenedUpper: true, y: [1 - 3 * 0x1p-52])
        #expect(claim.reducedCost == 3 * 0x1p-52 && !claim.lower && !claim.upper)
    }
}

/// Tests that fail on the code as it stands: one per defect reported.
struct Pre08Defects {
    /// `0.1·z + x + y ≤ 0.3` with z fixed at 3 and x, y in [0, 1]: forcing as written. The
    /// substitution leaves ru = 0.3 − fl(0.1·3) = −2⁻⁵⁴ and L = 0: d = 5.6e-17, which is
    /// 1.9e-16 of the 0.3 the row summed and far below ρ = 1e-10, but σ counts only what
    /// is left (1e-12·|ru| = 5.6e-29).
    @Test func aRowLeftByAnInexactSubstitutionIsForcing() {
        let lp = denseLP(rows: [[0.1, 1, 1]], rl: [-inf], ru: [0.3], c: [0, 1, 1], xl: [3, 0, 0], xu: [3, 1, 1])
        var ws = PresolveWorkspace(
            lp, tolerances: .default, mode: .full, options: .init(rules: Presolve.Options.Rules.v01.union(.forcingRows)))
        #expect(ws.fixedColumns() == nil && ws.ru == [-0x1p-54] && ws.minActivity(row: 0) == 0)
        let allowed = ws.forcingAllowances(row: 0, atMinimum: true)
        #expect(allowed.rounding == 1e-12 * 0x1p-54 && allowed.range == 1e-10)
        #expect(0x1p-54 + ws.forcingBoundRounding(row: 0, atMinimum: true) <= allowed.range)
        #expect(ws.rowShift[0] == 0.1 * 3 && 0x1p-54 <= 1e-12 * ws.rowShift[0])
        #expect(ws.forcingSide(row: 0) == .upper)                              // today: nil
    }

    /// A slack that the data state, 9e-11 on `x + y ≤ 1000 + 9e-11` (x in [1000, 2000], y in
    /// [0, 1]), is within σ = 1e-9 and ρ = 1e-10: P3 fixes y at 0. A second row multiplies
    /// what y lost by 1e12. (a) `1e12·y − v ≥ 50`, v in [0, 100]: feasible at
    /// (1000, 9.004e-11, 40) with no violation, and the presolve says infeasible. (b)
    /// `min −v`, `v − 1e12·y ≤ 0`: (1000, 9.004e-11, 90) is feasible with −90, and the
    /// presolve solves the problem whole with the objective 0.
    @Test func aSlackTheDataStateIsNotGivenUpWhereAnotherRowMultipliesIt() {
        let ru0 = 1000 + 9e-11
        let needs = denseLP(
            rows: [[1, 1, 0], [0, 1e12, -1]], rl: [-inf, 50], ru: [ru0, inf], c: [0, 0, 1], xl: [1000, 0, 0], xu: [2000, 1, 100])
        #expect(needs.maxViolation(at: [1000, ru0 - 1000, 40]) == (0, 0))
        #expect(Presolve.run(needs).outcome == .reduced)                       // today: .infeasible
        let lp = denseLP(
            rows: [[1, 1, 0], [0, -1e12, 1]], rl: [-inf, -inf], ru: [ru0, 0], c: [0, 0, -1], xl: [1000, 0, 0], xu: [2000, 1, 100])
        #expect(lp.maxViolation(at: [1000, ru0 - 1000, 90]) == (0, 0))
        let pre = Presolve.run(lp)
        #expect(pre.outcome != .solved || lp.internalObjective(at: pre.expandPrimal([])) <= -90)   // today: solved, 0
    }

    /// `87.3e6·x + 25.7e6·y ≥ 1071690000` with x ≤ 0 and y ≤ 41.7, written as
    /// `−87.3e6·x − 25.7e6·y ≤ −1071690000`: forcing as written (25.7e6 × 41.7 = 1071690000).
    /// In doubles the row has a slack of 7.3e-8 (41.7 is not a double), 6.8e-17 of what it
    /// sums; σ = 1.07e-3 and ρ = 8.73e-3. The first test compares the high part of L, which
    /// is one unit in the last place (1.19e-7) off the bound, with 1e-7 and refuses the row.
    @Test func aRowOfLargeTermsWithinBothMeasuresIsForcing() {
        let lp = denseLP(
            rows: [[-87_300_000, -25_700_000]], rl: [-inf], ru: [-1_071_690_000], c: [0, 0], xl: [-2, 33.7], xu: [0, 41.7])
        let ws = PresolveWorkspace(lp, tolerances: .default, mode: .full, options: .init(rules: [.forcingRows]))
        let allowed = ws.forcingAllowances(row: 0, atMinimum: true)
        let distance = (ws.minActivity(row: 0) - ws.ru[0]) + ws.activity.minFiniteLow[0]
        #expect(ws.minActivity(row: 0) - ws.ru[0] == -0x1p-23)                // one ulp: 1.19e-7
        #expect(abs(distance) < 1e-7 && abs(distance) <= allowed.rounding && abs(distance) <= allowed.range)
        #expect(ws.forcingBoundRounding(row: 0, atMinimum: true) == 0)
        try? "distance=\(distance) sigma=\(allowed.rounding) rho=\(allowed.range) E=\(ws.forcingBoundRounding(row: 0, atMinimum: true)) side=\(String(describing: ws.forcingSide(row: 0)))\n"
            .write(toFile: "/private/tmp/claude-501/s/917492272677/scratchpad/review-pre08/probes/first_test_row_\(ProcessInfo.processInfo.environment["PRE08_MUTANT"] ?? "none").out", atomically: true, encoding: .utf8)
        #expect(ws.forcingSide(row: 0) == .upper)
    }
}
