// Review of step MPR-04.1 (the dual of a doubleton equation whose removed column comes back
// basic, and the waiting duals kept current in the reverse walk). Two suites: one bare
// failing test per finding, and the confirmations. No engine: the reduced optima are given by
// hand or found by listing bases (`ReviewMPR04Step1Support.optimum`).

import Testing
@testable import ZTronLPCore
import ZTronLPTestSupport

enum ReviewMPR04Step1Support {
    typealias Rules = Presolve.Options.Rules

    /// The default rules without the two that move bounds without a step (M1, M3), and the rule.
    static let defaultRules = Rules.all.subtracting([.boundTightening, .integerRows]).union(.doubletonEquations)
    static let v01Rules = Rules.v01.union(.doubletonEquations)

    /// A presolve with its steps (`Presolve.steps` is private: the workspace's are read).
    struct Run {
        let pre: Presolve
        let steps: [Presolve.Step]
        var doubletons: [(row: Int, removed: Int, kept: Int, record: Presolve.DoubletonRecord)] {
            steps.compactMap {
                if case .doubleton(let row, let removed, let kept, let record) = $0 {
                    return (row, removed, kept, record)
                }
                return nil
            }
        }
    }

    /// The passes of mode `.reduceMILP` under `rules`; `nil` where they end the run.
    static func presolve(_ lp: CompiledLP, _ rules: Rules) -> Run? {
        var ws = PresolveWorkspace(lp, tolerances: .default, mode: .reduceMILP, options: .init(rules: rules))
        if ws.runPasses(stop: { false }) != nil { return nil }
        return Run(pre: ws.assemble(), steps: ws.steps)
    }

    /// The default rules called in an order drawn from `seed`, twelve calls, the last two the
    /// empty rows and columns: interleavings the order of a pass seldom makes.
    static func shuffled(_ lp: CompiledLP, _ seed: UInt64) -> Run? {
        var g = SeededGenerator(seed: seed &+ 77)
        var ws = PresolveWorkspace(lp, tolerances: .default, mode: .reduceMILP, options: .init(rules: defaultRules))
        for _ in 0..<12 {
            switch g.next() % 11 {
            case 0: if ws.fixedColumns() != nil { return nil }
            case 1: ws.redundantRows()
            case 2: ws.forcingRows()
            case 3: if ws.singletonRows() != nil { return nil }
            case 4: if ws.dominatedColumns() != nil { return nil }
            case 5: if ws.slackColumns() != nil { return nil }
            case 6: ws.freeColumnSingletons()
            case 7: if ws.duplicateRows() != nil { return nil }
            case 8: if ws.duplicateColumns() != nil { return nil }
            default: if ws.doubletonEquations() != nil { return nil }
            }
        }
        if ws.emptyRows() != nil || ws.emptyColumns() != nil { return nil }
        return Run(pre: ws.assemble(), steps: ws.steps)
    }

    /// One pass of the doubleton rule alone.
    static func alone(_ lp: CompiledLP) -> Run {
        var ws = PresolveWorkspace(
            lp, tolerances: .default, mode: .reduceMILP, options: .init(rules: [.doubletonEquations]))
        #expect(ws.doubletonEquations() == nil)
        return Run(pre: ws.assemble(), steps: ws.steps)
    }

    /// The matrix [A −I] dense, by column.
    static func dense(_ lp: CompiledLP) -> [[Double]] {
        var columns = [[Double]](repeating: [Double](repeating: 0, count: lp.m), count: lp.n + lp.m)
        for j in 0..<lp.n {
            for p in lp.a.colStart[j]..<lp.a.colStart[j + 1] { columns[j][Int(lp.a.rowIndex[p])] += lp.a.values[p] }
        }
        for i in 0..<lp.m { columns[lp.n + i][i] = -1 }
        return columns
    }

    /// Solves M z = r with partial pivoting; `nil` where M is singular to 1e-9.
    static func solve(_ matrix: [[Double]], _ rhs: [Double]) -> [Double]? {
        var a = matrix
        var b = rhs
        let m = b.count
        for k in 0..<m {
            var pivot = k
            for i in k..<m where abs(a[i][k]) > abs(a[pivot][k]) { pivot = i }
            if abs(a[pivot][k]) < 1e-9 { return nil }
            a.swapAt(k, pivot)
            b.swapAt(k, pivot)
            for i in (k + 1)..<Swift.max(m, k + 1) where a[i][k] != 0 {
                let f = a[i][k] / a[k][k]
                for c in k..<m { a[i][c] -= f * a[k][c] }
                b[i] -= f * b[k]
            }
        }
        var z = b
        for k in stride(from: m - 1, through: 0, by: -1) {
            for c in (k + 1)..<Swift.max(m, k + 1) { z[k] -= a[k][c] * z[c] }
            z[k] /= a[k][k]
        }
        return z
    }

    /// The point and the duals of the basis that `status` names: `nil` where it has not m
    /// basic columns, is singular, or names a bound that is not there.
    static func vertex(_ lp: CompiledLP, _ status: [BasisStatus]) -> (x: [Double], y: [Double])? {
        let n = lp.n
        let m = lp.m
        let columns = dense(lp)
        let basic = (0..<(n + m)).filter { status[$0] == .basic }
        guard basic.count == m else { return nil }
        let lower = lp.xl + lp.rl
        let upper = lp.xu + lp.ru
        var z = [Double](repeating: 0, count: n + m)
        var rhs = [Double](repeating: 0, count: m)
        for k in 0..<(n + m) where status[k] != .basic {
            switch status[k] {
            case .atLower, .fixed: z[k] = lower[k]
            case .atUpper: z[k] = upper[k]
            default: z[k] = 0
            }
            guard z[k].isFinite else { return nil }
            for i in 0..<m { rhs[i] -= columns[k][i] * z[k] }
        }
        let b = (0..<m).map { i in basic.map { columns[$0][i] } }
        let bT = basic.map { columns[$0] }
        guard let xb = solve(b, rhs), let y = solve(bT, basic.map { $0 < n ? lp.c[$0] : 0 }) else { return nil }
        for (k, column) in basic.enumerated() { z[column] = xb[k] }
        return (Array(z[0..<n]), y)
    }

    /// An optimal basis of a small problem, by listing all of them; `nil`: none found.
    static func optimum(_ lp: CompiledLP) -> (status: [BasisStatus], x: [Double], y: [Double])? {
        let n = lp.n
        let m = lp.m
        let lower = lp.xl + lp.rl
        let upper = lp.xu + lp.ru
        let columns = dense(lp)
        var chosen = Array(0..<m)
        while true {
            let bT = chosen.map { columns[$0] }
            if let y = solve(bT, chosen.map { $0 < n ? lp.c[$0] : 0 }) {
                var status = [BasisStatus](repeating: .basic, count: n + m)
                var ties: [Int] = []
                var possible = true
                let isBasic = Set(chosen)
                for k in 0..<(n + m) where !isBasic.contains(k) {
                    var d = k < n ? lp.c[k] : 0
                    for i in 0..<m { d -= columns[k][i] * y[i] }
                    if lower[k] == upper[k] {
                        status[k] = .fixed
                    } else if d > 1e-9 {
                        status[k] = .atLower
                        if !lower[k].isFinite { possible = false }
                    } else if d < -1e-9 {
                        status[k] = .atUpper
                        if !upper[k].isFinite { possible = false }
                    } else if lower[k].isFinite && upper[k].isFinite {
                        ties.append(k)
                    } else {
                        status[k] = lower[k].isFinite ? .atLower : (upper[k].isFinite ? .atUpper : .free)
                    }
                }
                if possible && ties.count <= 5 {
                    for mask in 0..<(1 << ties.count) {
                        for (t, k) in ties.enumerated() { status[k] = mask >> t & 1 == 0 ? .atLower : .atUpper }
                        if let v = vertex(lp, status), lp.maxViolation(at: v.x).bounds <= 1e-9,
                            lp.maxViolation(at: v.x).rows <= 1e-9
                        {
                            return (status, v.x, v.y)
                        }
                    }
                }
            }
            // The next choice of m out of n + m.
            var k = m - 1
            while k >= 0 && chosen[k] == n + k { k -= 1 }
            if k < 0 { return nil }
            chosen[k] += 1
            for q in (k + 1)..<Swift.max(m, k + 1) { chosen[q] = chosen[q - 1] + 1 }
        }
    }

    /// b·y and the bound terms of the reduced costs, the dual objective (minimization form).
    static func dualObjective(_ lp: CompiledLP, _ y: [Double]) -> Double {
        let d = lp.reducedCosts(forDuals: y)
        var value = lp.c0
        for i in 0..<lp.m where y[i] != 0 { value += y[i] * (y[i] > 0 ? lp.rl[i] : lp.ru[i]) }
        for j in 0..<lp.n where abs(d[j]) > 1e-9 { value += d[j] * (d[j] > 0 ? lp.xl[j] : lp.xu[j]) }
        return value
    }

    static func objective(_ lp: CompiledLP, _ x: [Double]) -> Double {
        zip(lp.c, x).reduce(lp.c0) { $0 + $1.0 * $1.1 }
    }

    /// A small model with a planted point: equations over two and three columns that make
    /// cascades, copies of rows (scaled), rows of one column, rows forced at a corner.
    static func model(_ seed: UInt64, dyadic: Bool = true) -> CompiledLP {
        var g = SeededGenerator(seed: seed)
        func pick(_ list: [Double]) -> Double { list[Int(g.next() % UInt64(list.count))] }
        func chance(_ percent: UInt64) -> Bool { g.next() % 100 < percent }
        let n = 4 + Int(g.next() % 4)
        var xl: [Double] = []
        var xu: [Double] = []
        var x: [Double] = []
        for _ in 0..<n {
            let value = pick([-2, -1, 0, 1, 2, 3])
            x.append(value)
            switch g.next() % 8 {
            case 0, 1, 6, 7: xl.append(-inf); xu.append(inf)
            case 2: xl.append(-60); xu.append(60)
            case 3: xl.append(value); xu.append(chance(50) ? value + 3 : inf)
            case 4: xl.append(chance(50) ? value - 2 : -inf); xu.append(value)
            default: xl.append(value - 1); xu.append(value + 2)
            }
        }
        let entries: [Double] = dyadic ? [1, -1, 2, -2, 1, -1, 4] : [1, -1, 2, 3, -3, 0.1, 0.7, -5]
        var rows: [[Double]] = []
        var rl: [Double] = []
        var ru: [Double] = []
        func add(_ row: [Double], equation: Bool, forced: Bool = false) {
            let value = zip(row, x).reduce(0) { $0 + $1.0 * $1.1 }
            rows.append(row)
            if equation {
                rl.append(value); ru.append(value)
            } else if forced {
                // The least activity over the box where it is finite, else the planted one.
                var least = 0.0
                for j in 0..<n where row[j] != 0 { least += row[j] * (row[j] > 0 ? xl[j] : xu[j]) }
                rl.append(-inf); ru.append(least.isFinite && least == value ? least : value + 1)
            } else {
                switch g.next() % 3 {
                case 0: rl.append(value - pick([0, 0, 1])); ru.append(inf)
                case 1: rl.append(-inf); ru.append(value + pick([0, 0, 1]))
                default: rl.append(value - pick([0, 1])); ru.append(value + pick([1, 2]))
                }
            }
        }
        func row(_ columns: [Int]) -> [Double] {
            var row = [Double](repeating: 0, count: n)
            for j in columns { row[j] = pick(entries) }
            return row
        }
        func some(_ count: Int) -> [Int] {
            var list = Array(0..<n)
            for k in 0..<count { list.swapAt(k, k + Int(g.next() % UInt64(n - k))) }
            return Array(list[0..<count])
        }
        // The equations along a path of columns: the first has two, the next also has the
        // column the one before it removes (sometimes).
        let path = some(Swift.min(n, 4))
        let length = 1 + Int(g.next() % 3)
        for t in 0..<length {
            var columns = [path[t], path[t + 1]]
            if t > 0 && chance(60) { columns.append(path[t - 1]) }
            add(row(columns), equation: true)
        }
        let others = 1 + Int(g.next() % 3)
        for _ in 0..<others {
            let kind = g.next() % 10
            if kind < 2 && !rows.isEmpty {
                // The two columns of an equation, so that the substitution leaves one.
                let t = Int(g.next() % UInt64(length))
                add(row([path[t], path[t + 1]]), equation: false)
            } else if kind < 4 && rows.count > length {
                let of = rows[length + Int(g.next() % UInt64(rows.count - length))]
                let factor = pick([1, 2, -1, -2])
                add(of.map { $0 * factor }, equation: false)
            } else if kind < 6 {
                add(row(some(2)), equation: false, forced: true)
            } else {
                add(row(some(2 + Int(g.next() % 2))), equation: chance(15))
            }
        }
        if chance(40), let of = rows.last {
            let factor = pick([2, -1, 0.5])
            add(of.map { $0 * factor }, equation: false)
        }
        // Costs from planted duals of the right signs, so that the planted point is optimal.
        var c = [Double](repeating: 0, count: n)
        for i in rows.indices {
            let value = zip(rows[i], x).reduce(0) { $0 + $1.0 * $1.1 }
            var y = 0.0
            if rl[i] == ru[i] { y = pick([-2, -1, 1, 2, 3]) } else if value == rl[i] { y = pick([0, 1, 2]) } else if value == ru[i] {
                y = pick([0, -1, -2])
            }
            for j in 0..<n { c[j] += y * rows[i][j] }
        }
        for j in 0..<n {
            if x[j] == xl[j] { c[j] += pick([0, 1, 2]) } else if x[j] == xu[j] { c[j] -= pick([0, 1, 2]) }
        }
        return denseLP(rows: rows, rl: rl, ru: ru, c: c, xl: xl, xu: xu)
    }

    /// `x_{t−1} + 2·x_t + x_{t+1} = 4` for t = 0..<length (the first without x_{−1}:
    /// `x_0 + x_1 = 2`), and with `side` a row `x_t + x_{t+1} + z_t ≥ 3`, z_t ≥ 0 with the
    /// cost 1, for each t. x_t = 2 − x_{t+1} leaves t by t: every side row keeps z_t alone.
    /// The point of ones is optimal with the costs 1 on every x_t but the last.
    /// `lastFirst` lists the side rows from the last equation's to the first's.
    static func chain(_ length: Int, side: Bool = true, lastFirst: Bool = false) -> CompiledLP {
        var entries: [(row: Int, col: Int, value: Double)] = []
        let n = length + 1 + (side ? length : 0)
        let m = length + (side ? length : 0)
        for t in 0..<length {
            if t > 0 { entries.append((t, t - 1, 1)) }
            entries.append((t, t, t > 0 ? 2 : 1))
            entries.append((t, t + 1, 1))
            if side {
                let row = lastFirst ? 2 * length - 1 - t : length + t
                entries.append((row, t, 1))
                entries.append((row, t + 1, 1))
                entries.append((row, length + 1 + t, 1))
            }
        }
        var c = [Double](repeating: 1, count: n)
        c[length] = 0
        var xl = [Double](repeating: -inf, count: n)
        var xu = [Double](repeating: inf, count: n)
        xl[length] = 0
        xu[length] = 1
        if side { for t in 0..<length { xl[length + 1 + t] = 0; xu[length + 1 + t] = inf } }
        let rl = (0..<m).map { $0 == 0 ? 2.0 : ($0 < length ? 4 : 3) }
        let ru = (0..<m).map { $0 == 0 ? 2.0 : ($0 < length ? 4 : inf) }
        return CompiledLP(
            a: SparseCSC.fromTriplets(rows: m, cols: n, entries), c: c, c0: 0, sense: .minimize,
            xl: xl, xu: xu, rl: rl, ru: ru, integerColumns: [], names: nil)
    }

    /// The basis the walk makes of a reduced one, with the duals and the point.
    static func expanded(_ run: Run, _ best: (status: [BasisStatus], x: [Double], y: [Double])) -> [BasisStatus] {
        let basic = best.status.indices.filter { best.status[$0] == .basic }.map { Int32($0) }
        return run.pre.expandBasis(Basis(status: best.status, basic: basic), duals: best.y, primal: best.x).status
    }

    /// No end of a kept column was given by a removed one: the case of step 1.
    static func ownEndsAlone(_ run: Run) -> Bool {
        run.doubletons.allSatisfy { !$0.record.lowerFromRemoved && !$0.record.upperFromRemoved }
    }

    /// Everything a hand model is asked: the point, the duals, the objective three ways, and
    /// the vertex of the expanded basis.
    static func ask(
        _ lp: CompiledLP, _ run: Run, reducedX: [Double], reducedY: [Double], x: [Double], y: [Double],
        objective: Double, sourceLocation: SourceLocation = #_sourceLocation
    ) {
        #expect(ownEndsAlone(run), "\(run.steps)", sourceLocation: sourceLocation)
        #expect(run.pre.reduced.n == reducedX.count && run.pre.reduced.m == reducedY.count, "\(run.steps)", sourceLocation: sourceLocation)
        guard run.pre.reduced.n == reducedX.count && run.pre.reduced.m == reducedY.count else { return }
        #expect(optimalityViolation(run.pre.reduced, x: reducedX, y: reducedY) <= 1e-12, "the pair by hand", sourceLocation: sourceLocation)
        let gotX = run.pre.expandPrimal(reducedX)
        let gotY = run.pre.expandDual(reducedY)
        #expect(gotX == x, sourceLocation: sourceLocation)
        #expect(gotY == y, sourceLocation: sourceLocation)
        #expect(optimalityViolation(lp, x: gotX, y: gotY) <= 1e-12, "\(lp.reducedCosts(forDuals: gotY))", sourceLocation: sourceLocation)
        #expect(abs(Self.objective(lp, gotX) - objective) <= 1e-12, sourceLocation: sourceLocation)
        #expect(abs(dualObjective(lp, gotY) - objective) <= 1e-12, "\(dualObjective(lp, gotY))", sourceLocation: sourceLocation)
        guard let best = optimum(run.pre.reduced) else {
            Issue.record("no optimal basis of the reduced problem", sourceLocation: sourceLocation)
            return
        }
        let status = expanded(run, best)
        let v = vertex(lp, status)
        #expect(v.map { optimalityViolation(lp, x: $0.x, y: $0.y) <= 1e-9 } == true, "\(status)", sourceLocation: sourceLocation)
    }

    static func workspace(_ lp: CompiledLP) -> PresolveWorkspace {
        PresolveWorkspace(lp, tolerances: .default, mode: .reduceMILP, options: .init(rules: defaultRules))
    }

    /// Whole data, all columns free, an optimum: (−2, 1, 3, 2) with the duals (2, 2, 1, 0, 0, 0)
    /// is an optimal pair in exact arithmetic (every reduced cost is 0).
    static let wholeModel = denseLP(
        rows: [[0, 2, -2, 0], [0, 2, 1, 2], [2, 0, 0, 1], [-1, 0, -1, 0], [4, 2, 0, -2], [8, 4, 0, -4]],
        rl: [-4, 9, -2, -inf, -11, -20], ru: [-4, 9, -2, 0, inf, inf], c: [2, 8, -2, 5],
        xl: [-inf, -inf, -inf, -inf], xu: [inf, inf, inf, inf])

    /// `x_t − 12.3·x_{t+1} = −11.3`, t = 0..<length, and `x_0 + 1024·z ≥ 1025`; the ones are
    /// the optimum. x_t is free but for the last, in [0, 1], which has two rows with slack
    /// besides. Costs: 2.9 on x_0, 1024 · 2.9 on z, −1 on the last column. The row's dual is
    /// 2.9 and pays the cost of x_0: every equation has the dual 0, and the last column
    /// alone has a reduced cost, −1.
    static func ratios(_ length: Int) -> CompiledLP {
        let q = 12.3
        let cost = 2.9
        var rows: [[Double]] = []
        for t in 0..<length {
            var row = [Double](repeating: 0, count: length + 2)
            row[t] = 1
            row[t + 1] = -q
            rows.append(row)
        }
        var last = [Double](repeating: 0, count: length + 2)
        last[0] = 1
        last[length + 1] = 1024
        rows.append(last)
        for sign in [1.0, -1] {
            var slack = [Double](repeating: 0, count: length + 2)
            slack[length] = 1
            slack[length + 1] = sign
            rows.append(slack)
        }
        var c = [Double](repeating: 0, count: length + 2)
        c[0] = cost
        c[length] = -1
        c[length + 1] = 1024 * cost
        var xl = [Double](repeating: -inf, count: length + 2)
        var xu = [Double](repeating: inf, count: length + 2)
        xl[length] = 0
        xu[length] = 1
        xl[length + 1] = 0
        return denseLP(
            rows: rows, rl: [Double](repeating: 1 - q, count: length) + [1025, -inf, -inf],
            ru: [Double](repeating: 1 - q, count: length) + [inf, 50, 50], c: c, xl: xl, xu: xu)
    }
}

// MARK: - Findings: red on the tree as it stands

@Suite struct ReviewMPR04Step1FindingTests {
    typealias S = ReviewMPR04Step1Support

    /// Six times the equations, six times the time: the fastest of two runs each, and 15
    /// allowed (the square would be 36). Each of the `length` singleton rows writes a dual,
    /// and each write computes again the dual of every equation before it
    /// (`PendingDoubletons.wrote`).
    @Test func theTimeOfTheDualExpansionGrowsWithTheChain() {
        let clock = ContinuousClock()
        var seconds: [Double] = []
        for length in [200, 1200] {
            let run = S.presolve(S.chain(length), S.v01Rules)
            var best = Double.infinity
            for _ in 0..<2 {
                let took = clock.measure { _ = run?.pre.expandDual([]) }
                best = Swift.min(best, Double(took.components.seconds) + Double(took.components.attoseconds) * 1e-18)
            }
            seconds.append(best)
        }
        print("ReviewMPR04Step1 chain, seconds for 200 and 1200 equations: \(seconds), ratio \(seconds[1] / seconds[0])")
        #expect(seconds[1] <= 15 * seconds[0], "\(seconds)")
    }

    /// The removed columns come back basic: their reduced costs are 0 to 1e-7 in the problem
    /// as given, also where the working costs grow along a chain (`ratios(_:)`: every
    /// equation's dual is 0 there; on the two shorter chains the duals of the expanded basis,
    /// solved for, give 0, and on the longest the listing finds no basis within 1e-9).
    /// What the known growth of a chain (reviews of MPR-03.6 and MPR-04.4) does to the duals.
    @Test func aChainOfRatiosLeavesTheRemovedColumnsReducedCostsAtZero() {
        for length in [4, 7, 10] {
            let lp = S.ratios(length)
            let run = S.alone(lp)
            #expect(run.doubletons.count == length && S.ownEndsAlone(run))
            // (Repair of item 76: with a row more left, the three duals below would trap.)
            guard run.pre.reduced.m == 3 else { continue }
            let y = run.pre.expandDual([2.9, 0, 0])
            let d = lp.reducedCosts(forDuals: y)
            let worst = (0..<length).map { abs(d[$0]) }.max() ?? 0
            let solved = S.optimum(run.pre.reduced).flatMap { S.vertex(lp, S.expanded(run, $0)) }.map { v in
                (0..<length).map { abs(lp.reducedCosts(forDuals: v.y)[$0]) }.max() ?? 0
            }
            print("ReviewMPR04Step1 ratios, \(length) equations: a removed column has \(worst), from the solved basis \(solved.map { "\($0)" } ?? "(none found)"); the last column \(d[length]); the working cost \(run.pre.reduced.c[0])")
            #expect(worst <= 1e-7, "\(length) equations: \(worst)")
        }
    }

    /// "and no other column has an entry in the equation" (the comment of
    /// `PendingDoubletons`), said of the problem as given. In a cascade the column an earlier
    /// step removed has one (2 of the 3 equations here).
    @Test func theEquationAsGivenHoldsItsTwoColumnsAlone() {
        let lp = S.chain(3, side: false)
        let run = S.alone(lp)
        let others = run.doubletons.map { step in
            (0..<lp.n).filter { $0 != step.removed && $0 != step.kept && S.dense(lp)[$0][step.row] != 0 }
        }
        #expect(others == [[], [], []], "\(others)")
    }

    /// Outside this step (the cost of MPR-03.5): whole data, an optimum, and the rule leaves
    /// a cost of rounding size on a free column, which is then said to improve forever.
    @Test func theRuleMakesNoColumnThatImprovesForeverOfAModelWithAnOptimum() {
        let lp = S.wholeModel
        let without = S.presolve(lp, .v01)
        let with = S.presolve(lp, S.v01Rules)
        #expect(optimalityViolation(lp, x: [-2, 1, 3, 2], y: [2, 2, 1, 0, 0, 0]) == 0)
        #expect(S.optimum(lp) != nil && without?.pre.unboundedColumn == nil && with?.pre.unboundedColumn == nil,
            "optimum \(String(describing: S.optimum(lp)?.x)), column \(String(describing: with?.pre.unboundedColumn))")
    }
}

// MARK: - Confirmations

@Suite struct ReviewMPR04Step1ConfirmationTests {
    typealias S = ReviewMPR04Step1Support

    /// (i) The kept column of the first equation is the removed one of the second, and the
    /// first removed column has an entry in the second equation: y0 reads y1.
    ///
    ///     min x0 + 2·x1 + 3·x2 + 2·x3,  x0 + x1 = 4,  x0 + 2·x1 + x2 = 9,  x0 + x2 + x3 ≥ 3
    ///
    /// and three rows with slack that make x0 and then x1 the shorter column.
    /// x0 = 4 − x1, then x1 = 5 − x2: `min 2·x2 + 2·x3 + 9`, `2·x2 + x3 ≥ 4`, x2 ≤ 1.
    /// y2 = 2, y1 = (1 + 2)/1 = 3 with the cost 1 and the entry −1 of then, y0 = 1 − 3 − 2.
    @Test func theKeptColumnOfOneStepIsTheRemovedOneOfTheNext() {
        let lp = denseLP(
            rows: [[1, 1, 0, 0], [1, 2, 1, 0], [1, 0, 1, 1], [0, 2, 1, 0], [0, 1, -1, 0], [0, 0, 1, 1]],
            rl: [4, 9, 3, -inf, -inf, -inf], ru: [4, 9, inf, 20, 20, 20], c: [1, 2, 3, 2],
            xl: [-inf, -inf, 0, 0], xu: [inf, inf, 1, 10])
        let run = S.alone(lp)
        #expect(run.doubletons.map { [$0.removed, $0.kept] } == [[0, 1], [1, 2]])
        #expect(run.doubletons.first?.record.column.map(\.row) == [1, 2])
        S.ask(
            lp, run, reducedX: [1, 2], reducedY: [2, 0, 0, 0], x: [0, 4, 1, 2], y: [-4, 3, 2, 0, 0, 0], objective: 15)
    }

    /// (ii) Two equations with one kept column, both removed columns in the third row.
    ///
    ///     min 2·x0 + 3·x1 + 5·x2 + 2·x3,  x0 + x2 = 4,  x1 + 2·x2 = 6,  x0 + x1 + x3 ≥ 4,  x2 + x3 ≤ 8
    @Test func twoEquationsShareTheirKeptColumn() {
        let lp = denseLP(
            rows: [[1, 0, 1, 0], [0, 1, 2, 0], [1, 1, 0, 1], [0, 0, 1, 1]], rl: [4, 6, 4, -inf], ru: [4, 6, inf, 8],
            c: [2, 3, 5, 2], xl: [-inf, -inf, 0, 0], xu: [inf, inf, 3, 10])
        let run = S.alone(lp)
        #expect(run.doubletons.map { [$0.removed, $0.kept] } == [[0, 2], [1, 2]])
        S.ask(lp, run, reducedX: [2, 0], reducedY: [1, 0], x: [2, 2, 2, 0], y: [1, 2, 1, 0], objective: 20)
    }

    /// (iii) Five equations in a chain, each removed column in the next equation, and a
    /// singleton row left by each: every dual written in the walk goes through all the
    /// equations before it (`chain(_:)` has the model). With the side rows in the other order
    /// the last equation's dual is written last, and only the others' reading of it brings
    /// them along.
    @Test func aChainOfFiveWithARowUndoneAtEachStep() {
        for lastFirst in [false, true] {
            let lp = S.chain(5, lastFirst: lastFirst)
            guard let run = S.presolve(lp, S.v01Rules) else { Issue.record("halted"); return }
            #expect(run.doubletons.map { [$0.removed, $0.kept] } == (0..<5).map { [$0, $0 + 1] })
            #expect(run.pre.statistics.fired(.singletonRows) == 5)
            S.ask(
                lp, run, reducedX: [], reducedY: [], x: [Double](repeating: 1, count: 11),
                y: [2, -2, 1, -1, 0, 1, 1, 1, 1, 1], objective: 10)
        }
    }

    /// The basis walk keeps the waiting duals too. A forcing row (`x1 + … ≤ 0`) is undone after
    /// a row that x0 has an entry in, and before the equation `x0 + x1 = 4`: the reduced cost
    /// of x1 it reads holds the equation's dual under that row's dual. With the dual as it
    /// was before, another column (or none) is made basic. Three writers: a forcing row, a
    /// merged row whose dual goes to its twin (which has no x0), a singleton row.
    @Test func theBasisWalkReadsTheWaitingDualsAsTheyAreThen() {
        let forced = denseLP(
            rows: [[1, 1, 0, 0, 0], [0, 1, 1, 0, 0], [1, 0, 0, 1, 1]], rl: [4, -inf, -inf], ru: [4, 0, 4],
            c: [0, 1, 0, -2, 0], xl: [-inf, 0, 0, 0, 0], xu: [inf, 10, 10, 10, 10])
        var ws = S.workspace(forced)
        #expect(ws.doubletonEquations() == nil)
        ws.forcingRows()
        S.ask(
            forced, .init(pre: ws.assemble(), steps: ws.steps), reducedX: [], reducedY: [], x: [4, 0, 0, 0, 0],
            y: [2, -1, -2], objective: 0)

        let merged = denseLP(
            rows: [[1, 1, 0, 0, 0], [1, 0, 1, 1, 0], [0, 0, 1, 1, 0], [0, 1, 0, 0, 1]], rl: [4, 4, 1, -inf],
            ru: [4, inf, inf, 0], c: [1, 0, 2, 3, 0], xl: [-inf, 0, 0, 0, 0], xu: [inf, 10, 10, 10, 10])
        ws = S.workspace(merged)
        #expect(ws.doubletonEquations() == nil)
        ws.forcingRows()
        #expect(ws.duplicateRows() == nil)
        S.ask(
            merged, .init(pre: ws.assemble(), steps: ws.steps), reducedX: [1, 0], reducedY: [2], x: [4, 0, 1, 0, 0],
            y: [1, 0, 2, -1], objective: 6)

        let single = denseLP(
            rows: [[1, 1, 0, 0], [1, 0, 1, 0], [0, 1, 0, 1]], rl: [4, 5, -inf], ru: [4, inf, 0], c: [3, 0, 2, -2],
            xl: [-inf, 0, 0, 0], xu: [inf, 10, 10, 10])
        ws = S.workspace(single)
        #expect(ws.doubletonEquations() == nil)
        ws.forcingRows()
        #expect(ws.singletonRows() == nil && ws.emptyColumns() == nil)
        S.ask(
            single, .init(pre: ws.assemble(), steps: ws.steps), reducedX: [], reducedY: [], x: [4, 0, 1, 0],
            y: [1, 2, -2], objective: 14)
    }

    /// A forcing row undone while the equation waits: the working entry of x1 in it is 2 and
    /// not the 3 as given, y1 = min(0, −3/2, −1) and y0 = 1 + 3/2 follows it.
    @Test func aForcingRowReadsTheProblemOfThen() {
        let lp = denseLP(
            rows: [[1, 1, 0], [1, 3, 1]], rl: [4, -inf], ru: [4, 6], c: [1, -2, -1], xl: [-20, 1, 0], xu: [20, 10, 10])
        var ws = S.workspace(lp)
        #expect(ws.doubletonEquations() == nil)
        ws.forcingRows()
        S.ask(
            lp, .init(pre: ws.assemble(), steps: ws.steps), reducedX: [], reducedY: [], x: [3, 1, 0],
            y: [2.5, -1.5], objective: 1)
    }

    /// Two rows merged before the substitution and parted after its step is undone: the
    /// equation's dual was the walk's to keep. (Computed again it would be 1.)
    @Test func aDualThatMovesAfterTheStepIsUndoneLeavesTheEquationsAlone() {
        let lp = denseLP(
            rows: [[1, 1, 0], [1, 0, 1], [2, 0, 2], [0, 1, 1], [0, 1, -1]], rl: [4, 1, 8, -inf, -inf],
            ru: [4, inf, inf, 20, 20], c: [1, -3, 2], xl: [-inf, 0, 0], xu: [inf, 1, 10])
        var ws = S.workspace(lp)
        #expect(ws.duplicateRows() == nil && ws.doubletonEquations() == nil)
        #expect(ws.steps.count == 2, "\(ws.steps)")
        S.ask(
            lp, .init(pre: ws.assemble(), steps: ws.steps), reducedX: [1, 1], reducedY: [2, 0, 0], x: [3, 1, 1],
            y: [-1, 0, 1, 0, 0], objective: 2)
    }

    /// A free column singleton (P6) taken after the substitution: its dual, 2, is there when
    /// the waiting equation is first computed.
    @Test func aFreeSingletonTakenAfterTheSubstitutionIsInTheFirstFormula() {
        let lp = denseLP(
            rows: [[1, 1, 0, 0], [1, 2, 1, 1], [0, 1, 1, 0]], rl: [4, 5, -inf], ru: [4, 5, 1], c: [1, 0, 1, 2],
            xl: [-inf, 0, 0, -inf], xu: [inf, 1, 1, inf])
        var ws = S.workspace(lp)
        #expect(ws.doubletonEquations() == nil)
        ws.freeColumnSingletons()
        #expect(ws.steps.count == 2, "\(ws.steps)")
        S.ask(
            lp, .init(pre: ws.assemble(), steps: ws.steps), reducedX: [1, 0], reducedY: [-1], x: [3, 1, 0, 0],
            y: [-1, 2, -1], objective: 3)
    }

    /// Y1 and Y2 for any duals, by exact arithmetic: under the rule alone, on data whose
    /// divisors are powers of two, every removed column has the reduced cost 0, every kept
    /// one its own of the reduced problem, bit for bit; and the same without costs (a ray).
    @Test func anyDualsGiveTheReducedCostsOfTheReducedProblemExactly() {
        var asked = 0
        var cascades = 0
        for seed in 0..<UInt64(1500) {
            let lp = S.model(seed)
            let run = S.alone(lp)
            let taken = run.doubletons
            guard !taken.isEmpty, S.ownEndsAlone(run) else { continue }
            guard taken.allSatisfy({ abs($0.record.removedCoefficient).significand == 1 }) else { continue }
            var g = SeededGenerator(seed: seed)
            let reducedY = (0..<run.pre.reduced.m).map { _ in Double(Int(g.next() % 17) - 8) / 4 }
            for objective in [true, false] {
                let y = run.pre.expandDual(reducedY, objective: objective)
                func costs(_ p: CompiledLP, _ y: [Double]) -> [Double] {
                    let a = S.dense(p)
                    return (0..<p.n).map { j in (0..<p.m).reduce(objective ? p.c[j] : 0) { $0 - a[j][$1] * y[$1] } }
                }
                let d = costs(lp, y)
                #expect(taken.allSatisfy { d[$0.removed] == 0 }, "seed \(seed), objective \(objective): \(d)")
                #expect(run.pre.columnOrigin.map { d[Int($0)] } == costs(run.pre.reduced, reducedY), "seed \(seed)")
                #expect(run.pre.rowOrigin.map { y[Int($0)] } == reducedY, "seed \(seed)")
            }
            asked += 1
            if taken.contains(where: { step in taken.contains { step.record.column.map(\.row).contains($0.row) } }) { cascades += 1 }
        }
        print("ReviewMPR04Step1 exact: \(asked) models, \(cascades) with an equation that reads another's dual")
        #expect(asked >= 200 && cascades >= 30, "\(asked) \(cascades)")
    }

    /// An optimal basis of the reduced problem gives an optimal pair and an optimal basis of
    /// the model, whatever rules ran before, between and after the substitutions (no end of a
    /// kept column from a removed one: the case of this step). The calls of the rules in a
    /// drawn order make the interleavings that a pass seldom does.
    @Test func everyInterleavingGivesAnOptimalPairAndBasis() {
        for name in ["v01", "default", "shuffled"] {
            for dyadic in [true, false] {
                var counts: [String: Int] = [:]
                var worst = 0.0
                for seed in 0..<UInt64(2500) {
                    let lp = S.model(seed, dyadic: dyadic)
                    let made = name == "shuffled"
                        ? S.shuffled(lp, seed) : S.presolve(lp, name == "v01" ? S.v01Rules : S.defaultRules)
                    guard let run = made, !run.doubletons.isEmpty, S.ownEndsAlone(run), run.pre.unboundedColumn == nil
                    else { continue }
                    // A row without bounds may have a nonbasic logical (`Y5_free_row_refuted`).
                    let reduced = run.pre.reduced
                    if (0..<reduced.m).contains(where: { reduced.rl[$0] == -inf && reduced.ru[$0] == inf }) { continue }
                    guard let best = S.optimum(reduced) else { continue }
                    counts["asked", default: 0] += 1
                    var met = false
                    for step in run.steps {
                        let kind = String("\(step)".prefix { $0 != "(" }.split(separator: ".").last ?? "")
                        if kind == "doubleton" { met = true; continue }
                        counts[(met ? "after " : "before ") + kind, default: 0] += 1
                    }
                    let pair = optimalityViolation(lp, x: run.pre.expandPrimal(best.x), y: run.pre.expandDual(best.y))
                    let v = S.vertex(lp, S.expanded(run, best))
                    let basis = v.map { optimalityViolation(lp, x: $0.x, y: $0.y) } ?? .infinity
                    worst = Swift.max(worst, pair, basis)
                    #expect(pair <= 1e-9 && basis <= 1e-9, "\(name) \(dyadic) \(seed): pair \(pair), basis \(basis)")
                }
                print("ReviewMPR04Step1 \(name), dyadic \(dyadic): worst \(worst), \(counts.sorted { $0.key < $1.key }.map { "\($0.key) \($0.value)" })")
                #expect(counts["asked", default: 0] >= 400)
            }
        }
    }

    /// The equation multiplied by s has the dual over s, and nothing else moves; the sense of
    /// the model does not enter (the costs are those of the minimization form).
    @Test func theScaleAndTheSignOfTheEquationAndTheSenseOfTheModel() {
        for s in [1.0, -1, -2, 0.5, -0.25] {
            for sense in [ObjectiveSense.minimize, .maximize] {
                let lp = denseLP(
                    rows: [[s, s, 0, 0], [1, 2, 1, 0], [1, 0, 1, 1]], rl: [4 * s, 9, 3], ru: [4 * s, 9, inf],
                    c: [1, 2, 3, 2], xl: [-inf, -inf, 0, 0], xu: [inf, inf, 1, 10], sense: sense)
                let y = S.alone(lp).pre.expandDual([2])
                #expect(y == [-4 / s, 3, 2], "s \(s) \(sense): \(y)")
            }
        }
    }

    /// Without duals the walk writes none and asks for none: m basic columns, a basis that
    /// factors, the equations' logicals `.fixed`.
    @Test func withoutDualsTheWalkStillGivesABasis() {
        for length in [1, 5, 40] {
            let lp = S.chain(length)
            guard let run = S.presolve(lp, S.v01Rules) else { Issue.record("halted"); return }
            let status = run.pre.expandBasis(.allLogical(for: run.pre.reduced)).status
            #expect(status.filter { $0 == .basic }.count == lp.m)
            #expect((0..<length).allSatisfy { status[lp.n + $0] == .fixed })
            #expect(S.vertex(lp, status) != nil)
        }
    }

    /// The sum of the first formula is a plain one. Its error is the rounding of its own terms:
    /// with terms of 1e12 that cancel d_j is some 1e-4, and never above (n + 2)·ulp(1)·Σ|a·y|.
    @Test func theRoundingOfTheFormulaIsThatOfItsTerms() {
        var g = SeededGenerator(seed: 5)
        var largest = 0.0
        for _ in 0..<2000 {
            let a = (0..<4).map { _ in g.uniform(in: -3...3) }
            let lp = denseLP(
                rows: [[g.uniform(in: 0.5...2), 1, 0], [a[0], 1, 1], [a[1], 1, 2], [a[2], 1, 3], [a[3], 1, 4]],
                rl: [1, -inf, -inf, -inf, -inf], ru: [1, 50, 50, 50, 50], c: [0.7, 1, 1],
                xl: [-inf, 0, 0], xu: [inf, 1, 1])
            let run = S.alone(lp)
            #expect(run.doubletons.count == 1)
            let reducedY = (0..<4).map { _ in g.uniform(in: -1e12...1e12) }
            let y = run.pre.expandDual(reducedY)
            let d = abs(lp.reducedCosts(forDuals: y)[0])
            let terms = (0..<5).reduce(0.7) { $0 + abs(S.dense(lp)[0][$1] * y[$1]) }
            #expect(d <= 7 * Double.ulpOfOne * terms)
            largest = Swift.max(largest, d / (Double.ulpOfOne * terms))
        }
        print("ReviewMPR04Step1 rounding: at most \(largest) units of the terms")
    }
}
