// Rule P5 (slack column singletons, PRE-10) through the simplex as a caller runs it: the
// basis an answer carries names the values of the answer's own point. Fix cycle of PRE-10
// (2026-12-12), defect C: the simplex took its basis from the forms of `expandBasis` that
// are given no point, which choose a bound for a removed slack by the bounds alone. The
// tests here use the default presolve, so they judge the rule only once it is among the
// default rules (PRE-10.6); before that they hold without it.

import Testing
import ZTronLPCore
import ZTronLPNumerics
@testable import ZTronLPSimplex

@Suite struct SlackColumnsBasisEngineTests {
    struct Generator {
        var state: UInt64
        init(_ seed: UInt64) { state = seed &+ 0x9E37_79B9_7F4A_7C15 }
        mutating func next() -> UInt64 {
            state = state &+ 0x9E37_79B9_7F4A_7C15
            var z = state
            z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
            z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
            return z ^ (z >> 31)
        }
        mutating func pick<T>(_ xs: [T]) -> T { xs[Int(next() % UInt64(xs.count))] }
    }

    /// A small problem with an optimum, by construction: 2 to 4 columns in [−5, 5] with a
    /// cost (so the objective is bounded), 1 to 3 rows over them, and in every row one or two
    /// slacks (cost 0, entry of either sign, in no other row) whose bounds are finite, one-sided
    /// or absent. No row is an equation: a range, `≥` or `≤`, placed around the activity of a
    /// point inside every column's bounds (so the problem is feasible).
    static func instance(_ seed: UInt64) -> CompiledLP {
        var g = Generator(seed)
        let k = 2 + Int(g.next() % 3)
        let m = 1 + Int(g.next() % 3)
        var c: [Double] = [], xl: [Double] = [], xu: [Double] = [], inside: [Double] = []
        for _ in 0..<k {
            c.append(g.pick([-2, -1, 0.5, 1, 3]))
            xl.append(-5); xu.append(5)
            inside.append(Double(g.next() % 7) - 3)
        }
        var rows: [[Double]] = (0..<m).map { _ in (0..<k).map { _ in g.pick([0, 1, -1, 2, 0.5]) } }
        for i in 0..<m {
            for _ in 0..<(1 + Int(g.next() % 2)) {
                let a: Double = g.pick([1, -1, 2.5, -0.5, 3, -7])
                let lower: Double, upper: Double, value: Double
                switch g.next() % 4 {
                case 0: lower = 0; upper = g.pick([1, 4, 10]); value = upper / 2
                case 1: lower = g.pick([0, -2, 1]); upper = .infinity; value = lower + 1
                case 2: lower = -.infinity; upper = g.pick([0, 3]); value = upper - 1
                default: lower = -.infinity; upper = .infinity; value = 0
                }
                for r in 0..<m { rows[r].append(r == i ? a : 0) }
                c.append(0); xl.append(lower); xu.append(upper); inside.append(value)
            }
        }
        var rl: [Double] = [], ru: [Double] = []
        for i in 0..<m {
            var activity = 0.0
            for j in 0..<c.count { activity += rows[i][j] * inside[j] }
            switch g.next() % 3 {
            case 0: rl.append(activity - 1); ru.append(activity + 2)
            case 1: rl.append(activity - 1); ru.append(.infinity)
            default: rl.append(-.infinity); ru.append(activity + 1)
            }
        }
        return denseLP(c: c, rows: rows, rl: rl, ru: ru, xl: xl, xu: xu)
    }

    /// Whether a status names the value `v` of a column or a row with the bounds `l`, `u`: a
    /// nonbasic one sits on the bound it names, to 1e-9 relative; one called free has no
    /// bound and sits at 0; one called fixed has equal bounds. A basic one is not judged.
    static func names(_ status: BasisStatus, _ v: Double, _ l: Double, _ u: Double) -> Bool {
        func near(_ a: Double, _ b: Double) -> Bool { abs(a - b) <= 1e-9 * (1 + abs(b)) }
        switch status {
        case .basic: return true
        case .atLower: return l.isFinite && near(v, l)
        case .atUpper: return u.isFinite && near(v, u)
        case .fixed: return l == u && near(v, l)
        case .free: return !l.isFinite && !u.isFinite && near(v, 0)
        }
    }

    /// 400 generated problems, each method, the default presolve: the answer is optimal (the
    /// family has an optimum by construction), its basis has exactly m basic columns and
    /// factors on the problem as given, and every nonbasic status, of a column or of a row's
    /// logical, names the value the answer's own point gives it. With P5 among the default
    /// rules the presolve removes slacks of the family, so at least one firing is expected
    /// then; the count of firings is in the message.
    @Test(arguments: [Simplex.Method.dual, .primal])
    func theBasisOfAnAnswerNamesTheValuesOfItsOwnPoint(_ method: Simplex.Method) async throws {
        var wrongStatuses = 0, wrongCounts = 0, notFactorable = 0, notOptimal = 0, fired = 0, withSlack = 0
        var first = ""
        for seed in UInt64(0)..<400 {
            let lp = Self.instance(seed)
            let firings = Presolve.run(lp).statistics.fired(.slackColumns)
            fired += firings
            if firings > 0 { withSlack += 1 }
            let analysis = try await Simplex(method).solve(lp)
            guard analysis.status == .optimal, let x = analysis.primal else {
                notOptimal += 1
                if first.isEmpty { first = "seed \(seed): \(analysis.status)" }
                continue
            }
            let basis = analysis.basis
            if basis.basic.count != lp.m || basis.status.filter({ $0 == .basic }).count != lp.m
                || basis.status.count != lp.n + lp.m
            {
                wrongCounts += 1
                if first.isEmpty { first = "seed \(seed): \(basis.basic.count) basic of \(lp.m) rows" }
                continue
            }
            var factorization = DenseLUBasis()
            do { try factorization.refactor(basic: basis.basic, lp: lp) } catch {
                notFactorable += 1
                if first.isEmpty { first = "seed \(seed): the basis \(basis.basic) does not factor" }
            }
            let activity = lp.rowActivity(x)
            for j in 0..<lp.n where !Self.names(basis.status[j], x[j], lp.xl[j], lp.xu[j]) {
                wrongStatuses += 1
                if first.isEmpty {
                    first = "seed \(seed): column \(j) is \(basis.status[j]) at \(x[j]) in [\(lp.xl[j]), \(lp.xu[j])]"
                }
            }
            for i in 0..<lp.m where !Self.names(basis.status[lp.n + i], activity[i], lp.rl[i], lp.ru[i]) {
                wrongStatuses += 1
                if first.isEmpty {
                    first = "seed \(seed): row \(i) is \(basis.status[lp.n + i]) at \(activity[i]) in [\(lp.rl[i]), \(lp.ru[i])]"
                }
            }
        }
        let summary =
            "\(method): P5 fired \(fired) times on \(withSlack) of 400 problems; statuses that do not name their value \(wrongStatuses), wrong counts \(wrongCounts), bases that do not factor \(notFactorable), not optimal \(notOptimal); first: \(first)"
        #expect(notOptimal == 0, "\(summary)")
        #expect(wrongCounts == 0, "\(summary)")
        #expect(notFactorable == 0, "\(summary)")
        #expect(wrongStatuses == 0, "\(summary)")
        if Presolve.Options.Rules.all.contains(.slackColumns) { #expect(fired > 0, "\(summary)") }
    }

    /// The smallest case, by hand: `min x`, `3 ≤ x + s ≤ 8`, x in [0, 10], s in [1, 4].
    /// The optimum is x = 0 (its cost is 1 and x ≥ 0), which needs s ≥ 3. With the slack
    /// removed the row is `3 − 4 ≤ x ≤ 8 − 1`, x = 0 lies strictly inside, and the value the
    /// postsolve gives the slack is the nearest of its bounds that keeps the row: stage 2
    /// tries s = 1 (row at 1 < 3, no), then s = 4 (row at 4, yes). So the point is (0, 4):
    /// x nonbasic at its lower bound, s nonbasic at its upper bound, the row's logical basic
    /// at 4, strictly inside [3, 8]. One basic column for one row.
    @Test(arguments: [Simplex.Method.dual, .primal])
    func aSlackOfARangeIsNamedAtTheBoundItsValueIsOn(_ method: Simplex.Method) async throws {
        let lp = denseLP(c: [1, 0], rows: [[1, 1]], rl: [3], ru: [8], xl: [0, 1], xu: [10, 4])
        let analysis = try await Simplex(method).solve(lp)
        #expect(analysis.status == .optimal)
        #expect(analysis.objectiveValue == 0)
        let x = try #require(analysis.primal)
        #expect(x[0] == 0)
        #expect(x[1] >= 3 && x[1] <= 4, "s = \(x[1])")
        let basis = analysis.basis
        #expect(basis.status.filter { $0 == .basic }.count == 1, "\(basis.status)")
        #expect(Self.names(basis.status[1], x[1], 1, 4), "s is \(basis.status[1]) at \(x[1])")
        #expect(Self.names(basis.status[2], x[0] + x[1], 3, 8), "the row is \(basis.status[2]) at \(x[0] + x[1])")
    }
}
