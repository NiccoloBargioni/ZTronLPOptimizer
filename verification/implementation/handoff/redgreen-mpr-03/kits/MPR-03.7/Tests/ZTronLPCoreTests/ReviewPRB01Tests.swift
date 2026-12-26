// Review of group PRB-01 (probing on binary columns, `Presolve.Options.Rules.probing`):
// findings kept as bare failing tests (`ReviewPRB01FindingTests`), and what the reviewer
// checked and found sound where the group's own tests do not pin it, with a test for each
// mutant of the group's code that the group's tests let pass (`ReviewPRB01ConfirmationTests`).

import Foundation
import Testing
import ZTronLPTestSupport
@testable import ZTronLPCore

/// The reviewer's models and checks, shared by the two suites.
enum ReviewPRB01Support {
    typealias Rules = Presolve.Options.Rules

    /// The rules whose every reduction keeps every mixed-integer point of the model (as a
    /// point of the reduced problem, or through the value a removed column was fixed at):
    /// those of v0.1 but the empty columns (which send a column to its best bound), P2, P3
    /// and M1, with probing.
    static let keeping: Rules = [
        .fixedColumns, .singletonRows, .emptyRows, .integerRounding, .redundantRows, .forcingRows,
        .boundTightening, .probing,
    ]

    /// How many seeds a sweep reads: `REVIEW_PRB01_SEEDS` when it is set (the reviewer's own
    /// long runs), else `standard`.
    static func seeds(_ standard: Int) -> Int {
        if let text = ProcessInfo.processInfo.environment["REVIEW_PRB01_SEEDS"], let count = Int(text) { return count }
        return standard
    }

    /// A small mixed model, seeded, built for probing: three to eight binaries, now and then
    /// one general integer column (in [0, 3] or [−1, 2]), zero to two continuous columns with
    /// every kind of bound (finite, half-bounded, free), and three to seven rows of the shapes
    /// probing finds something in: packing, implication, cover, exactly-one, the pair that
    /// forces a column to 0, a tie `z − k·x ≤ r` of a general or continuous column to a
    /// binary (a big-M row), a tie from below, an equation with a continuous column (a free
    /// singleton when the column is free: P6), a knapsack row, and random rows around a
    /// reference point. A continuous column without cost in one row is a slack (P5); two
    /// continuous columns are now and then multiples (P8). Some seeds have no point, some
    /// are unbounded.
    static func model(_ seed: UInt64) -> CompiledLP {
        var rng = SeededGenerator(seed: seed &* 0x2545_F491_4F6C_DD1D &+ 0x9B01)
        let nb = rng.integer(in: 3...8)
        let ng = rng.chance(0.35) ? 1 : 0
        let nc = rng.integer(in: 0...2)
        let n = nb + ng + nc
        var xl = [Double](repeating: 0, count: n)
        var xu = [Double](repeating: 1, count: n)
        var reference = [Double](repeating: 0, count: n)
        for j in 0..<nb { reference[j] = rng.chance(0.4) ? 1 : 0 }
        for j in nb..<(nb + ng) {
            if rng.chance(0.5) { xl[j] = 0; xu[j] = 3 } else { xl[j] = -1; xu[j] = 2 }
            reference[j] = Double(rng.integer(in: Int(xl[j])...Int(xu[j])))
        }
        for j in (nb + ng)..<n {
            switch rng.integer(in: 0...5) {
            case 0: xl[j] = 0; xu[j] = 4
            case 1: xl[j] = 0; xu[j] = .infinity
            case 2: xl[j] = -.infinity; xu[j] = .infinity
            case 3: xl[j] = -2; xu[j] = 3
            case 4: xl[j] = -.infinity; xu[j] = 2
            default: xl[j] = 0; xu[j] = 10
            }
            let lo = xl[j].isFinite ? xl[j] : -2
            let hi = xu[j].isFinite ? xu[j] : 3
            reference[j] = lo + (hi - lo) * Double(rng.integer(in: 0...4)) / 4
        }
        let binaries = Array(0..<nb)
        let generals = Array(nb..<(nb + ng))
        let continuous = Array((nb + ng)..<n)
        var rows: [[Double]] = []
        var rl: [Double] = []
        var ru: [Double] = []
        func pick(_ count: Int, from pool: [Int]) -> [Int] {
            var source = pool
            var chosen: [Int] = []
            for _ in 0..<Swift.min(count, source.count) {
                chosen.append(source.remove(at: rng.integer(in: 0...(source.count - 1))))
            }
            return chosen
        }
        func add(_ entries: [(Int, Double)], _ lower: Double, _ upper: Double) {
            var row = [Double](repeating: 0, count: n)
            for (j, v) in entries { row[j] += v }
            rows.append(row)
            rl.append(lower)
            ru.append(upper)
        }
        func activity(_ entries: [(Int, Double)]) -> Double { entries.reduce(0) { $0 + $1.1 * reference[$1.0] } }
        let wanted = rng.integer(in: 3...7)
        while rows.count < wanted {
            switch rng.integer(in: 0...10) {
            case 0:  // packing
                add(pick(rng.integer(in: 2...3), from: binaries).map { ($0, 1) }, -.infinity, 1)
            case 1:  // implication x ≤ y
                let c = pick(2, from: binaries)
                add([(c[0], 1), (c[1], -1)], -.infinity, 0)
            case 2:  // cover
                add(pick(rng.integer(in: 2...3), from: binaries).map { ($0, 1) }, 1, .infinity)
            case 3:  // exactly one
                let c = pick(2, from: binaries)
                add([(c[0], 1), (c[1], 1)], 1, 1)
            case 4:  // x ≤ y and x + y ≤ 1: x is 0
                let c = pick(2, from: binaries)
                add([(c[0], 1), (c[1], -1)], -.infinity, 0)
                add([(c[0], 1), (c[1], 1)], -.infinity, 1)
            case 5:  // a tie from above: z − k·x ≤ r, z general or continuous
                let others = generals + continuous
                guard let z = others.isEmpty ? nil : others[rng.integer(in: 0...(others.count - 1))] else { continue }
                let x = pick(1, from: binaries)[0]
                add([(z, 1), (x, -Double(rng.integer(in: 2...6)))], -.infinity, Double(rng.integer(in: 0...1)))
            case 6:  // a tie from below: z + k·x ≥ r
                let others = generals + continuous
                guard let z = others.isEmpty ? nil : others[rng.integer(in: 0...(others.count - 1))] else { continue }
                let x = pick(1, from: binaries)[0]
                add([(z, 1), (x, Double(rng.integer(in: 1...4)))], Double(rng.integer(in: 0...3)), .infinity)
            case 7:  // an equation with a continuous column
                guard !continuous.isEmpty else { continue }
                let y = continuous[rng.integer(in: 0...(continuous.count - 1))]
                let c = pick(2, from: binaries)
                let entries = [(c[0], 1.0), (c[1], -2.0), (y, [1, -1, 2][rng.integer(in: 0...2)])]
                let side = activity(entries)
                add(entries, side, side)
            case 8:  // a knapsack row
                let c = pick(rng.integer(in: 2...4), from: binaries)
                let entries = c.map { ($0, Double(rng.integer(in: 1...5))) }
                add(entries, -.infinity, Swift.max(activity(entries), Double(rng.integer(in: 1...6))))
            case 9:  // a random row around the reference point
                let c = pick(rng.integer(in: 2...4), from: Array(0..<n))
                let entries = c.map { ($0, Double(rng.chance(0.5) ? rng.integer(in: 1...3) : -rng.integer(in: 1...3))) }
                let side = activity(entries)
                let slack = Double(rng.integer(in: 0...2))
                switch rng.integer(in: 0...2) {
                case 0: add(entries, -.infinity, side + slack)
                case 1: add(entries, side - slack, .infinity)
                default: add(entries, side - slack, side + slack)
                }
            default:  // a big-M row: z ≤ M·x over a continuous z
                guard !continuous.isEmpty else { continue }
                let z = continuous[rng.integer(in: 0...(continuous.count - 1))]
                let x = pick(1, from: binaries)[0]
                add([(z, 1), (x, -Double(rng.integer(in: 3...10)))], -.infinity, 0)
            }
        }
        var c = (0..<n).map { _ in Double(rng.integer(in: -3...3)) }
        if let y = continuous.first, rng.chance(0.3) {
            // A slack: one row, no cost.
            let keep = rng.integer(in: 0...(rows.count - 1))
            for i in rows.indices where i != keep { rows[i][y] = 0 }
            if rows[keep][y] == 0 { rows[keep][y] = 1 }
            c[y] = 0
        }
        if continuous.count == 2, rng.chance(0.3) {
            // The second continuous column a multiple of the first.
            let lambda = [1.0, 2, -1][rng.integer(in: 0...2)]
            for i in rows.indices { rows[i][continuous[1]] = lambda * rows[i][continuous[0]] }
            c[continuous[1]] = lambda * c[continuous[0]]
        }
        let sense: ObjectiveSense = rng.chance(0.5) ? .minimize : .maximize
        return denseLP(
            rows: rows, rl: rl, ru: ru, c: c, xl: xl, xu: xu, sense: sense,
            integer: (0..<(nb + ng)).map { Int32($0) })
    }

    /// `model(seed)` with noise at the size of the feasibility tolerance, as
    /// `ReviewMPR01Support.noisyModel` makes it: each finite row side moved by one of 0,
    /// ±3e-8, ±6e-8, ±1.2e-7, a row now and then scaled by 1000 or 1/1000, and now and then
    /// a continuous column's upper bound moved the same way.
    static func noisyModel(_ seed: UInt64) -> CompiledLP {
        let lp = model(seed)
        var rng = SeededGenerator(seed: seed &* 104_729 &+ 0x0B01)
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

    /// `lp` with its column bounds replaced.
    static func with(_ lp: CompiledLP, xl: [Double], xu: [Double]) -> CompiledLP {
        CompiledLP(
            a: lp.a, c: lp.c, c0: lp.c0, sense: lp.sense, xl: xl, xu: xu, rl: lp.rl, ru: lp.ru,
            integerColumns: lp.integerColumns, names: lp.names, scaling: lp.scaling, transpose: lp.aT)
    }

    /// Every assignment of the integer columns of `lp` (whole values within 1e-9 of the
    /// bounds) that the continuous columns can complete to a point of `lp`, each with one
    /// such point (a vertex the oracle `ReviewMPR01Support.optimum` found; `nil` when the
    /// completion is unbounded and the oracle gives no point). `nil` when the model cannot
    /// be enumerated (an integer column without finite bounds, more than four continuous
    /// columns, more than `limit` assignments).
    static func points(_ lp: CompiledLP, limit: Int = 4096, rowTolerance: Double = 1e-9) -> [(assignment: [Double], point: [Double]?)]? {
        let mask = lp.integerMask()
        let ints = (0..<lp.n).filter { mask[$0] }
        let hasContinuous = ints.count < lp.n
        var lower: [Int] = []
        var count: [Int] = []
        var size = 1
        for j in ints {
            guard lp.xl[j].isFinite, lp.xu[j].isFinite else { return nil }
            let low = Int((lp.xl[j] - 1e-9).rounded(.up))
            let high = Int((lp.xu[j] + 1e-9).rounded(.down))
            lower.append(low)
            count.append(Swift.max(0, high - low + 1))
            size *= Swift.max(0, high - low + 1)
            if size > limit { return nil }
        }
        var found: [(assignment: [Double], point: [Double]?)] = []
        if size == 0 { return found }
        var digit = [Int](repeating: 0, count: ints.count)
        for _ in 0..<size {
            var xl = lp.xl
            var xu = lp.xu
            var assignment = [Double](repeating: 0, count: ints.count)
            for (p, j) in ints.enumerated() {
                assignment[p] = Double(lower[p] + digit[p])
                xl[j] = assignment[p]
                xu[j] = assignment[p]
            }
            if hasContinuous {
                switch ReviewMPR01Support.optimum(of: with(lp, xl: xl, xu: xu)) {
                case .optimal(_, let point): found.append((assignment, point))
                case .unbounded: found.append((assignment, nil))
                case .infeasible, .refused: break
                }
            } else {
                let point = xl
                let activity = lp.rowActivity(point)
                var holds = true
                for i in 0..<lp.m {
                    var magnitude = 0.0
                    for j in 0..<lp.n where point[j] != 0 {
                        for p in lp.a.colStart[j]..<lp.a.colStart[j + 1] where Int(lp.a.rowIndex[p]) == i {
                            magnitude += abs(lp.a.values[p] * point[j])
                        }
                    }
                    let allowance = rowTolerance * Swift.max(1, magnitude)
                    if lp.rl[i] - activity[i] > allowance || activity[i] - lp.ru[i] > allowance { holds = false }
                }
                if holds { found.append((assignment, point)) }
            }
            var p = digit.count - 1
            while p >= 0 && digit[p] == count[p] - 1 {
                digit[p] = 0
                p -= 1
            }
            if p >= 0 { digit[p] += 1 }
        }
        return found
    }

    /// What a run that keeps every point lost of the points of `truth`: for each, a line
    /// that says how. A point is kept when its kept columns lie in the reduced bounds and
    /// rows (within 1e-7·max(1, |side|, Σ|a·x|)) and each removed column takes in
    /// `expandPrimal` the value it has in the point (exactly for an integer column, to 1e-7
    /// for a continuous one). A completion without a point (unbounded) is kept when the
    /// reduced problem with the same integer values has a completion.
    static func lost(_ lp: CompiledLP, _ pre: Presolve, truth: [(assignment: [Double], point: [Double]?)]) -> [String] {
        var lines: [String] = []
        if truth.isEmpty { return lines }
        if case .infeasible(let reason) = pre.outcome {
            return ["declared infeasible (\(reason)); \(truth.count) assignments have a point, the first \(truth[0].assignment)"]
        }
        let mask = lp.integerMask()
        let reduced = pre.reduced
        let kept = Set(pre.columnOrigin.map { Int($0) })
        for (assignment, point) in truth {
            guard let point else {
                // The reduced problem with these integer values.
                var full = [Double](repeating: 0, count: lp.n)
                var p = 0
                for j in 0..<lp.n where mask[j] {
                    full[j] = assignment[p]
                    p += 1
                }
                var xl = reduced.xl
                var xu = reduced.xu
                let reducedMask = reduced.integerMask()
                for (k, origin) in pre.columnOrigin.enumerated() where reducedMask[k] {
                    xl[k] = Swift.max(xl[k], full[Int(origin)])
                    xu[k] = Swift.min(xu[k], full[Int(origin)])
                }
                if ReviewMPR01Support.optimum(of: with(reduced, xl: xl, xu: xu)) == .infeasible {
                    lines.append("the assignment \(assignment) (unbounded completion) has no completion in the reduced problem")
                }
                continue
            }
            let restricted = pre.columnOrigin.map { point[Int($0)] }
            for k in 0..<reduced.n {
                let room = 1e-7 * Swift.max(1, abs(restricted[k]))
                if restricted[k] < reduced.xl[k] - room || restricted[k] > reduced.xu[k] + room {
                    lines.append("the point \(point): reduced column \(k) (column \(pre.columnOrigin[k])) is \(restricted[k]), outside [\(reduced.xl[k]), \(reduced.xu[k])]")
                }
            }
            let activity = reduced.rowActivity(restricted)
            for i in 0..<reduced.m {
                var magnitude = 0.0
                for k in 0..<reduced.n {
                    for p in reduced.a.colStart[k]..<reduced.a.colStart[k + 1] where Int(reduced.a.rowIndex[p]) == i {
                        magnitude += abs(reduced.a.values[p] * restricted[k])
                    }
                }
                let room = 1e-7 * Swift.max(1, magnitude, abs(reduced.rl[i].isFinite ? reduced.rl[i] : 0), abs(reduced.ru[i].isFinite ? reduced.ru[i] : 0))
                if reduced.rl[i] - activity[i] > room || activity[i] - reduced.ru[i] > room {
                    lines.append("the point \(point): reduced row \(i) has activity \(activity[i]), outside [\(reduced.rl[i]), \(reduced.ru[i])]")
                }
            }
            let expanded = pre.expandPrimal(restricted)
            for j in 0..<lp.n where !kept.contains(j) {
                let off = abs(expanded[j] - point[j])
                if mask[j] ? off != 0 : off > 1e-7 * Swift.max(1, abs(point[j])) {
                    lines.append("the point \(point): removed column \(j) is \(point[j]), expandPrimal gives \(expanded[j])")
                }
            }
        }
        return lines
    }

    /// The value of a literal at a point.
    static func value(_ literal: Literal, _ point: [Double]) -> Double {
        literal.complemented ? 1 - point[Int(literal.column)] : point[Int(literal.column)]
    }

    /// The edges of `edges` that a point of `truth` has both literals of at 1.
    static func brokenEdges(_ edges: [(Literal, Literal)], _ lp: CompiledLP, truth: [(assignment: [Double], point: [Double]?)]) -> [String] {
        var lines: [String] = []
        let mask = lp.integerMask()
        for (assignment, _) in truth {
            var full = [Double](repeating: .nan, count: lp.n)
            var p = 0
            for j in 0..<lp.n where mask[j] {
                full[j] = assignment[p]
                p += 1
            }
            for (a, b) in edges where value(a, full) == 1 && value(b, full) == 1 {
                lines.append("the assignment \(assignment) has both literals of the edge (\(a.column)\(a.complemented ? "̄" : ""), \(b.column)\(b.complemented ? "̄" : "")) at 1")
            }
        }
        return lines
    }
}

@Suite struct ReviewPRB01ConfirmationTests {
    typealias Rules = Presolve.Options.Rules
    typealias S = ReviewPRB01Support

    /// Brief, "What to look for" 1 and judge-first 1: on seeded mixed models (binaries, a
    /// general integer, continuous columns with every kind of bound, equations, big-M rows,
    /// plants for P5, P6 and P8, infeasible and unbounded seeds):
    /// - under the point-keeping rules with `.probing` every mixed-integer point of the model
    ///   is kept, and every edge holds at every one of them;
    /// - under `Rules.milp.union(.probing)` the reduced optimum, expanded, is the model's
    ///   (`ReviewMPR01Support.disagreement` at 1e-9), and an unbounded model is not called
    ///   infeasible.
    @Test func probingKeepsThePointsTheEdgesAndTheOptimumOfMixedModels() {
        let count = S.seeds(150)
        var enumerated = 0, assignments = 0, fired = 0, firedMilp = 0, edges = 0, infeasible = 0, unbounded = 0
        var lostWith = 0, lostWithout = 0, brokenEdges = 0, wrongWith = 0, wrongWithout = 0
        var removedBefore = [0, 0, 0], baseInfeasible = 0, probeInfeasible = 0
        for seed in 0..<UInt64(count) {
            let lp = S.model(seed)
            guard let truth = S.points(lp) else { continue }
            enumerated += 1
            assignments += truth.count
            if truth.isEmpty { infeasible += 1 }

            let keeping = Presolve.run(lp, mode: .reduceMILP, options: .init(rules: S.keeping))
            let keepingWithout = Presolve.run(lp, mode: .reduceMILP, options: .init(rules: S.keeping.subtracting(.probing)))
            if keeping.statistics.fired(.probing) > 0 { fired += 1 }
            let lost = S.lost(lp, keeping, truth: truth)
            let lostBefore = S.lost(lp, keepingWithout, truth: truth)
            if !lostBefore.isEmpty { lostWithout += 1 }
            if !lost.isEmpty {
                lostWith += 1
                if lostBefore.isEmpty {
                    Issue.record("seed \(seed): with .probing \(lost.count) lost, the first: \(lost[0])")
                }
            }
            var workspace = PresolveWorkspace(lp, tolerances: .default, mode: .reduceMILP, options: .init(rules: S.keeping))
            _ = workspace.runPasses(stop: { false })
            edges += workspace.probingEdges.count
            let broken = S.brokenEdges(workspace.probingEdges, lp, truth: truth)
            if !broken.isEmpty {
                brokenEdges += 1
                Issue.record("seed \(seed): \(broken.count) broken edges, the first: \(broken[0])")
            }

            // (MPR-03.6: the doubleton equations joined the pass of mode `.reduceMILP` after
            // the floor below was set; the two runs keep the rule set it was set with,
            // `Rules.milp` without that member. With the member the rule substitutes what
            // probing found on 37 of these models:
            // `PresolveMILPTests.probingWithTheDoubletonRuleOnTheMixedModels`.)
            let milp = Presolve.run(
                lp, mode: .reduceMILP, options: .init(rules: Rules.milp.union(.probing).subtracting(.doubletonEquations)))
            let milpWithout = Presolve.run(lp, mode: .reduceMILP, options: .init(rules: Rules.milp.subtracting(.doubletonEquations)))
            if milp.statistics.fired(.probing) > 0 {
                firedMilp += 1
                for (k, rule) in [Rules.slackColumns, .freeColumnSingletons, .duplicateColumns].enumerated() where milp.statistics.fired(rule) > 0 {
                    removedBefore[k] += 1
                }
            }
            if case .infeasible(let reason) = milp.outcome {
                if reason.contains("before the first probe") { baseInfeasible += 1 }
                if reason.contains("has no value") { probeInfeasible += 1 }
            }
            let truthOptimum = ReviewMPR01Support.optimum(of: lp)
            if truthOptimum == .unbounded {
                unbounded += 1
                if case .infeasible(let reason) = milp.outcome { Issue.record("seed \(seed): unbounded, called infeasible: \(reason)") }
            }
            let wrong = ReviewMPR01Support.disagreement(lp, milp, tolerance: 1e-9)
            let wrongBefore = ReviewMPR01Support.disagreement(lp, milpWithout, tolerance: 1e-9)
            if wrongBefore != nil { wrongWithout += 1 }
            if let wrong {
                wrongWith += 1
                if wrongBefore == nil { Issue.record("seed \(seed): Rules.milp with .probing: \(wrong)") }
            }
        }
        print("ReviewPRB01 mixed: \(count) seeds, \(enumerated) enumerated, \(assignments) feasible assignments, \(infeasible) infeasible, \(unbounded) unbounded; probing fired on \(fired) (keeping) and \(firedMilp) (milp); \(edges) edges; lost with/without probing \(lostWith)/\(lostWithout); broken edges on \(brokenEdges); optimum wrong with/without \(wrongWith)/\(wrongWithout); with probing fired under milp, P5/P6/P8 fired on \(removedBefore); base infeasible \(baseInfeasible), both probes infeasible \(probeInfeasible)")
        #expect(enumerated == count && fired * 2 > count && firedMilp * 2 > count, "probing has to have had something to do")
        #expect(lostWith == 0 && brokenEdges == 0 && wrongWith == 0)
        // Measured on 3000 seeds: the base propagation never ended a run (open choice 11), and
        // nothing was lost, broken or wrong (`scratch/sweep-3000.log` of the review).
        #expect(baseInfeasible == 0)
    }

    /// Judge-first 6 and open choice 11, measured: on models with tolerance-sized noise
    /// (`noisyModel`, and `ReviewMPR01Support.noisyModel`), what `Rules.milp` with and
    /// without `.probing` loses against the oracle (`ReviewMPR01Support.category`), and how
    /// often the run with probing ends infeasible at its base propagation or at a probe.
    @Test func whatProbingCostsOnModelsWithNoise() {
        let count = S.seeds(150)
        var categories: [String: (with: Int, without: Int)] = [:]
        var worse: [String] = []
        var better: [String] = []
        var baseInfeasible = 0, probeInfeasible = 0, fired = 0, compared = 0
        for family in ["prb01", "mpr01"] {
            for seed in 0..<UInt64(count) {
                let lp = family == "prb01" ? S.noisyModel(seed) : ReviewMPR01Support.noisyModel(seed)
                let truth = ReviewMPR01Support.optimum(of: lp)
                guard truth != .refused else { continue }
                compared += 1
                let with = Presolve.run(lp, mode: .reduceMILP, options: .init(rules: Rules.milp.union(.probing)))
                let without = Presolve.run(lp, mode: .reduceMILP, options: .init(rules: .milp))
                if with.statistics.fired(.probing) > 0 { fired += 1 }
                if case .infeasible(let reason) = with.outcome {
                    if reason.contains("before the first probe") { baseInfeasible += 1 }
                    if reason.contains("has no value") { probeInfeasible += 1 }
                }
                let a = ReviewMPR01Support.category(lp, with, truth: truth)
                let b = ReviewMPR01Support.category(lp, without, truth: truth)
                if let a { categories[a, default: (0, 0)].with += 1 }
                if let b { categories[b, default: (0, 0)].without += 1 }
                if a != b {
                    if a != nil { worse.append("\(family) \(seed): with \(a!) (\(with.outcome)), without \(b ?? "fine")") }
                    else { better.append("\(family) \(seed): without \(b!), with fine") }
                }
            }
        }
        print("ReviewPRB01 noise: \(compared) models compared; probing fired on \(fired); base infeasible \(baseInfeasible), probe infeasible \(probeInfeasible); categories (with, without) \(categories.sorted { $0.key < $1.key })")
        print("ReviewPRB01 noise: worse with probing \(worse.count): \(worse.prefix(12))")
        print("ReviewPRB01 noise: better with probing \(better.count): \(better.prefix(12))")
        // Measured on 3000 seeds of each family (6000 models): the base propagation never
        // ended a run; with probing 10 models came out worse than without (5 declared
        // infeasible, 5 an optimum lost) and 1 better; each one worked out (611, 594, 1082,
        // 2107) is a model whose answer in exact arithmetic differs from the one within the
        // tolerance, and the run with probing has the exact one (no exact point is lost:
        // `probingKeepsTheExactPointsOfModelsWithNoise`). On 3000 clean seeds of the mixed
        // family nothing differs.
        #expect(baseInfeasible == 0)
        #expect(worse.count * 100 <= compared, "worse with probing on \(worse.count) of \(compared)")
    }

    /// Judge-first 6, the exact points: on pure-integer models with tolerance-sized noise,
    /// the points that hold every row to 1e-13 (exact up to the rounding of the activity),
    /// and whether the point-keeping rules lose one with `.probing` that they keep without it.
    @Test func probingKeepsTheExactPointsOfModelsWithNoise() {
        let count = S.seeds(150)
        var models = 0, points = 0, lostWith = 0, lostWithout = 0, fired = 0
        for seed in 0..<UInt64(count) {
            let lp = S.noisyModel(seed)
            guard lp.integerColumns.count == lp.n, let truth = S.points(lp, rowTolerance: 1e-13) else { continue }
            models += 1
            points += truth.count
            let with = Presolve.run(lp, mode: .reduceMILP, options: .init(rules: S.keeping))
            let without = Presolve.run(lp, mode: .reduceMILP, options: .init(rules: S.keeping.subtracting(.probing)))
            if with.statistics.fired(.probing) > 0 { fired += 1 }
            let a = S.lost(lp, with, truth: truth)
            let b = S.lost(lp, without, truth: truth)
            if !a.isEmpty { lostWith += 1 }
            if !b.isEmpty { lostWithout += 1 }
            if !a.isEmpty && b.isEmpty { Issue.record("seed \(seed): with .probing an exact point is lost: \(a[0])") }
        }
        print("ReviewPRB01 exact points under noise: \(models) pure-integer models, \(points) exact points; probing fired on \(fired); models losing an exact point with/without probing \(lostWith)/\(lostWithout)")
    }

    /// Brief, "What to look for" 2: wherever the work limit stops probing, what it has
    /// concluded stays and keeps every point and every edge valid. On 100 mixed models under
    /// the point-keeping rules, for the factors 1, 2, 3, 5 and 10 (the factor 0 is the run
    /// without the rule, whole).
    @Test func whatProbingConcludesUnderASmallWorkLimitIsKeptAndValid() {
        var runs = 0, firedRuns = 0
        for seed in 0..<UInt64(S.seeds(100)) {
            let lp = S.model(seed)
            guard let truth = S.points(lp) else { continue }
            let without = ProbingTests.passes(lp, rules: S.keeping.subtracting(.probing))
            let zero = ProbingTests.passes(lp, rules: S.keeping, factor: 0)
            #expect(without.result.map(ProbingTests.whole) == zero.result.map(ProbingTests.whole), "seed \(seed), factor 0")
            for factor in [1, 2, 3, 5, 10] {
                let run = ProbingTests.passes(lp, rules: S.keeping, factor: factor)
                runs += 1
                if (run.result?.statistics.fired(.probing) ?? 0) > 0 || !run.workspace.probingEdges.isEmpty { firedRuns += 1 }
                if let pre = run.result {
                    let lost = S.lost(lp, pre, truth: truth)
                    #expect(lost.isEmpty, "seed \(seed), factor \(factor): \(lost.first ?? "")")
                } else {
                    #expect(truth.isEmpty, "seed \(seed), factor \(factor): the run ended infeasible, \(truth.count) assignments have a point")
                }
                let broken = S.brokenEdges(run.workspace.probingEdges, lp, truth: truth)
                #expect(broken.isEmpty, "seed \(seed), factor \(factor): \(broken.first ?? "")")
            }
        }
        print("ReviewPRB01 work limit: \(runs) runs with a factor of 1 to 10, probing concluded something on \(firedRuns)")
        #expect(firedRuns > 0)
    }

    /// Open choice 7: with `maxPasses` 0 probing runs on the problem as given and, where it
    /// replaced a bound, the one pass after it runs all the same. On 100 mixed models under
    /// the point-keeping rules every point is kept, and the run without the rule is the
    /// identity where probing replaced nothing.
    @Test func withNoPassesProbingStillRunsAndKeepsEveryPoint() {
        var extraPass = 0
        for seed in 0..<UInt64(S.seeds(100)) {
            let lp = S.model(seed)
            guard let truth = S.points(lp) else { continue }
            let pre = Presolve.run(lp, mode: .reduceMILP, options: .init(rules: S.keeping, maxPasses: 0))
            let without = Presolve.run(lp, mode: .reduceMILP, options: .init(rules: S.keeping.subtracting(.probing), maxPasses: 0))
            #expect(without.columnOrigin.count == lp.n, "seed \(seed)")
            if pre.statistics.boundsTightened > 0 { extraPass += 1 }
            let lost = S.lost(lp, pre, truth: truth)
            #expect(lost.isEmpty, "seed \(seed): \(lost.first ?? "")")
        }
        print("ReviewPRB01 maxPasses 0: probing replaced a bound (and one pass followed) on \(extraPass) models")
        #expect(extraPass > 0)
    }

    /// Brief, "What to look for" 2: the same model gives the same result, whole, and the same
    /// edges, twenty times over (40 mixed models, `Rules.milp` with `.probing`).
    @Test func probingIsDeterministic() {
        for seed in 0..<UInt64(40) {
            let lp = S.model(seed)
            let first = ProbingTests.passes(lp, rules: Rules.milp.union(.probing))
            let hash = first.result.map(ProbingTests.whole)
            let edges = ProbingTests.pairs(first.workspace.probingEdges)
            for _ in 1..<20 {
                let again = ProbingTests.passes(lp, rules: Rules.milp.union(.probing))
                #expect(again.result.map(ProbingTests.whole) == hash, "seed \(seed)")
                #expect(ProbingTests.pairs(again.workspace.probingEdges) == edges, "seed \(seed)")
            }
        }
    }

    /// A bound that a conclusion's propagation makes pass the column's other bound inside
    /// the tolerance is not written back (the column keeps its working bounds, as the doc
    /// comment of `probeAll()` says). Kills the mutant that drops `guard lower <= upper`.
    /// Binaries x, w and a continuous y in [0, 1]; `x + w ≤ 1`, `x − w ≤ 0` (x = 1 has no
    /// point: x is fixed at 0), `y + x ≥ 1 + 1.5e-7`. With x at 0 the propagator puts y ≥
    /// 1 + 5e-8 (the row's allowance without y's own term is τ = 1e-7), above y ≤ 1 by less
    /// than the room of a continuous column: no crossing for it, `.consistent`.
    @Test func aBoundCrossedInsideTheToleranceIsNotWrittenBack() {
        let lp = denseLP(
            rows: [[1, 1, 0], [1, -1, 0], [1, 0, 1]], rl: [-.infinity, -.infinity, 1 + 1.5e-7], ru: [1, 0, .infinity],
            c: [0, 0, 0], xl: [0, 0, 0], xu: [1, 1, 1], integer: [0, 1])
        var propagator = ProbingTests.base(lp)
        let conclusion = ProbingTests.probeAndConclude(0, on: &propagator)
        #expect(conclusion.fixedAt == 0 && conclusion.state == .consistent)
        #expect(propagator.lower[2] > 1 && propagator.upper[2] == 1, "\(propagator.lower[2])")
        let run = ProbingTests.passes(lp, rules: [.fixedColumns, .probing])
        #expect(run.result?.outcome == .reduced)
        #expect(run.result?.statistics.fired(.probing) == 1)
        #expect(run.workspace.xl[2] == 0 && run.workspace.xu[2] == 1)
        #expect(run.result?.columnOrigin == [1, 2])
        #expect(run.result?.reduced.xl == [0, 0] && run.result?.reduced.xu == [1, 1])
    }

    /// The write-back takes the propagator's bound only where it is tighter than the working
    /// one: an integer column whose working upper bound is 2.9999995 is read by the
    /// propagator as 3 (rule 6's rounding with the integrality tolerance), and keeps
    /// 2.9999995 when a conclusion moves its other side. Kills the mutant that writes the
    /// propagator's bounds as they are. Binaries x, w, an integer z in [0, 2.9999995];
    /// `x + w ≤ 1`, `x − w ≤ 0` (x fixed at 0), `z + 3x ≥ 2` (then z ≥ 2).
    @Test func theWriteBackNeverLoosensAWorkingBound() {
        let lp = denseLP(
            rows: [[1, 1, 0], [1, -1, 0], [3, 0, 1]], rl: [-.infinity, -.infinity, 2], ru: [1, 0, .infinity],
            c: [0, 0, 0], xl: [0, 0, 0], xu: [1, 1, 2.9999995], integer: [0, 1, 2])
        #expect(LinearPropagator(lp).upper[2] == 3)
        let run = ProbingTests.passes(lp, rules: [.fixedColumns, .probing])
        #expect(run.result?.statistics.fired(.probing) == 1)
        #expect(run.workspace.xl[2] == 2)
        #expect(run.workspace.xu[2] == 2.9999995, "\(run.workspace.xu[2])")
    }
}

@Suite struct ReviewPRB01FindingTests {
    typealias Rules = Presolve.Options.Rules

    /// The text of a source file of the package, read from the tree the test was built from.
    static func source(_ path: String) -> String {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        return (try? String(contentsOf: root.appendingPathComponent(path), encoding: .utf8)) ?? ""
    }

    /// The text of a source file with the doc-comment markers and line breaks taken out, so
    /// that a sentence is found across lines.
    static func prose(_ path: String) -> String {
        source(path).split(separator: "\n").map { line in
            var text = line.trimmingCharacters(in: .whitespaces)
            if text.hasPrefix("///") { text = String(text.dropFirst(3)) }
            return text.trimmingCharacters(in: .whitespaces)
        }.joined(separator: " ")
    }

    /// Medium. `probeAll()`'s doc comment (PresolveRules+Probing.swift, "What is written")
    /// says: "The bounds that the base propagation found before the first probe are not
    /// written: they are not probing's conclusions" (the author's open choice 2 says the
    /// same). The write-back walks the columns of the trail above the base, but writes each
    /// one's bounds as the propagator holds them, both sides: a side the base propagation
    /// tightened is written whenever a conclusion moved the other side. Binaries x, w, y and
    /// an integer z in [0, 10]; `x + w ≤ 1`, `x − w ≤ 0` (x fixed at 0 by probing), `z + y ≤ 5`
    /// (the base propagation's z ≤ 5), `z + 3x ≥ 3` (z ≥ 3 once x is 0). Under
    /// `[.fixedColumns, .probing]` z ends in [3, 5] (without the rule [0, 10]): the 5 is the
    /// base propagation's, written and counted (`boundsTightened` 3, where the conclusions
    /// moved 2 sides, x's upper and z's lower). Sound (the base bound is valid); the sentence
    /// is false. Repair: say that a column a conclusion changed takes all the propagator's
    /// bounds, the base's included (or write only the sides above the base). Green when the
    /// sentence is gone, or when z keeps 10.
    @Test func theBaseBoundsAreWrittenWhereTheDocCommentSaysTheyAreNot() {
        let lp = denseLP(
            rows: [[1, 1, 0, 0], [1, -1, 0, 0], [0, 0, 1, 1], [3, 0, 0, 1]],
            rl: [-.infinity, -.infinity, -.infinity, 3], ru: [1, 0, 5, .infinity],
            c: [0, 0, 0, 0], xl: [0, 0, 0, 0], xu: [1, 1, 1, 10], integer: [0, 1, 2, 3])
        let without = ProbingTests.passes(lp, rules: [.fixedColumns])
        #expect(without.workspace.xu[3] == 10)
        let run = ProbingTests.passes(lp, rules: [.fixedColumns, .probing])
        let says = Self.prose("Sources/ZTronLPCore/Model/PresolveRules+Probing.swift")
            .contains("base propagation found before the first probe are not written")
        print("ReviewPRB01 finding 1: z in [\(run.workspace.xl[3]), \(run.workspace.xu[3])], boundsTightened \(run.result?.statistics.boundsTightened ?? -1), fired \(run.result?.statistics.fired(.probing) ?? -1); the sentence is there: \(says)")
        #expect(!says || run.workspace.xu[3] == 10, "z's upper bound is \(run.workspace.xu[3]), the base propagation's, written")
    }

    /// Medium. The doc comment of `Presolve.run(_:tolerances:mode:options:stop:)`
    /// (Presolve.swift) says that between two questions of `stop` "lie at most about three
    /// sweeps over the stored nonzeros". With `.probing` the question before probing is
    /// followed by up to `probingWorkFactor` = 50 sweeps of the propagator (measured on a
    /// chain `x0 ≤ x1 ≤ … ≤ x39` of binaries: 3918 entries visited over 78 stored, 50.2
    /// sweeps, before the next question). The author named it (open choice 8) and left it.
    /// Repair: name probing's 50·nnz in the sentence, or ask `stop` inside `probeAll()`.
    @Test func theThreeSweepsBetweenTwoQuestionsOfStopDoNotHoldWithProbing() {
        let text = Self.prose("Sources/ZTronLPCore/Model/Presolve.swift")
        let says = text.contains("between two questions lie at most about three sweeps")
        let range = text.range(of: "between two questions lie at most about three sweeps")
        let after = range.map { String(text[$0.upperBound...].prefix(400)) } ?? ""
        #expect(!says || after.contains("probing"), "the sentence stands without a word on probing")
    }

    /// Medium. The public doc comment of `Presolve.Statistics.boundsTightened` lists what is
    /// counted there ("by a singleton row, by integer rounding, by bound tightening by
    /// activity …, and by a forcing row and a dominated column …"), and the doc comment of
    /// `PresolveWorkspace.record` lists "what one firing is" rule by rule and the rules that
    /// pass `boundsTightened`. Since PRB-01.6 probing adds to both (`fired(.probing)`, one per
    /// fixing, hull side and edge; `boundsTightened`, the working bounds it replaced), and
    /// neither list names it. Repair: one clause in each.
    @Test func theListsOfWhatIsCountedDoNotNameProbing() {
        let presolve = Self.prose("Sources/ZTronLPCore/Model/Presolve.swift")
        let workspace = Self.prose("Sources/ZTronLPCore/Model/PresolveWorkspace.swift")
        func paragraph(_ text: String, from start: String, to end: String) -> String {
            guard let a = text.range(of: start), let b = text.range(of: end, range: a.upperBound..<text.endIndex) else { return "" }
            return String(text[a.lowerBound..<b.lowerBound])
        }
        let statistics = paragraph(presolve, from: "Column bounds that were tightened:", to: "public internal(set) var boundsTightened")
        let record = paragraph(workspace, from: "The one place that touches `steps` and `statistics`.", to: "mutating func record(")
        #expect(!statistics.isEmpty && !record.isEmpty)
        #expect(statistics.contains("probing"), "Statistics.boundsTightened does not name probing")
        #expect(record.contains("probing"), "PresolveWorkspace.record does not name probing")
    }
}
