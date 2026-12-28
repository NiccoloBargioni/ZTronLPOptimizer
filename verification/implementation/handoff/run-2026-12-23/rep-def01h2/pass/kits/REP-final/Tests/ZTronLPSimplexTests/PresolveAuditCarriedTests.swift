// The repair of finding H2 of the group review of DEF-01 (specification v0.2 §13.1, step
// DEF-01.8; §13.17 item 84): the replay of the postsolve under the `.presolve` audit names a step
// for what the step adds, and not for what the answer of the reduced problem missed before any
// step was undone (`MissesOfTheReducedAnswer` in `Presolve+Audit.swift`). Healthy programs on
// which no step may be named, turned duals that have to be named at the step where they show, and
// small programs with the numbers written out. Target: ZTronLPSimplexTests.

import Foundation
import Testing
@testable import ZTronLPCore
import ZTronLPNumerics
@testable import ZTronLPSimplex
@testable import ZTronLPTestSupport

@Suite struct PresolveAuditCarriedTests {
    typealias G = ReviewDEF01Group
    typealias Reduced = (x: [Double], y: [Double], d: [Double], basis: Basis)

    static var audited: SolveContext {
        var context = SolveContext()
        context.audit = [.presolve]
        return context
    }

    /// The step an audited solve ended on, in its own words; `nil` where the audit named none.
    static func named(_ answer: SimplexAnalysis) -> String? {
        if case .numericalFailure(let text) = answer.status, text.contains("presolve audit") { return text }
        return nil
    }

    // MARK: - Healthy solves

    /// Solves each program without the audit and with it: the steps named, and the programs on which the
    /// audited solve is not the plain one bit for bit.
    static func compare(_ seeds: [Int], method: (Int) -> Simplex.Method) async throws -> (named: [String], different: [String]) {
        var named: [String] = [], different: [String] = []
        for s in seeds {
            let lp = G.healthy(s).lp
            let plain = try await Simplex(method(s)).solve(lp)
            let audited = try await Simplex(method(s)).solve(lp, context: Self.audited)
            if let text = Self.named(audited) {
                named.append("s\(s) \(method(s)): \(text)")
            } else if audited.status != plain.status || audited.primal != plain.primal || audited.dual != plain.dual
                || audited.objectiveValue != plain.objectiveValue || audited.basis.status != plain.basis.status
                || audited.iterations != plain.iterations || audited.postsolveRepairs != plain.postsolveRepairs {
                different.append("s\(s) \(method(s)): audited \(audited.status), plain \(plain.status)")
            }
        }
        return (named, different)
    }

    /// 1,020 programs over 4, 6 and 8 decades on seeds that no review used (even seeds dual, odd
    /// seeds primal). Before the repair the replay named a step on 41 of them.
    @Test(arguments: 0..<10) func noStepOfAHealthySolveIsNamedOverFourToEightDecades(chunk: Int) async throws {
        let all = (5_000..<6_700).filter { ($0 / 5) % 5 >= 2 }
        #expect(all.count == 1_020)
        let seeds = stride(from: chunk, to: all.count, by: 10).map { all[$0] }
        let found = try await Self.compare(seeds) { $0 % 2 == 0 ? .dual : .primal }
        print("DEF-01 audit over 4 to 8 decades, chunk \(chunk): \(seeds.count) solves, a step named on \(found.named.count), another answer on \(found.different.count)")
        #expect(found.named.isEmpty && found.different.isEmpty, "\(found.named) \(found.different)")
    }

    /// The review's own 300 programs, over 0 to 8 decades. Before the repair 8 were named.
    @Test(arguments: 0..<3) func noStepIsNamedOnTheReviews300Programs(chunk: Int) async throws {
        let seeds = stride(from: chunk, to: 300, by: 3).map { $0 * 3 + 1 }
        let found = try await Self.compare(seeds) { _ in .dual }
        #expect(found.named.isEmpty && found.different.isEmpty, "\(found.named) \(found.different)")
    }

    /// Eleven of the 41, on which it is not enough to know what the reduced answer misses at a place: a
    /// step makes a miss of another size of it. A dominated column behind a dual of the wrong sign
    /// (5466, 6666, 6224), a singleton row whose side is left of large terms (5149, 5295, 6020,
    /// 5720), a redundant row behind a value beyond its bound (6071, 6541), and what the split of a
    /// merged column cuts off (5948, 5399).
    @Test(arguments: [5466, 6666, 6224, 5149, 5295, 6020, 5720, 6071, 6541, 5948, 5399])
    func noStepIsNamedWhereAStepMakesTheMissLarger(s: Int) async throws {
        let found = try await Self.compare([s]) { $0 % 2 == 0 ? .dual : .primal }
        #expect(found.named.isEmpty && found.different.isEmpty, "\(found.named) \(found.different)")
    }

    /// The test of the pass of 2026-12-24 that did not repair the finding, as it stood: 125 healthy
    /// programs over 8 decades on seeds the review did not use, where the solve without the audit
    /// solves nothing again; and on each whose reduced answer holds the first turned dual that starts a second solve is
    /// named by the audit.
    @Test func theAuditNamesNoStepForWhatWasCarried() async throws {
        let context = Self.audited
        var solved = 0, carried = 0, faults = 0
        var named: [String] = [], unnamed: [String] = []
        for s in 2_000..<2_625 where (s / 5) % 5 == 4 {
            let lp = G.healthy(s).lp
            let plain = try await Simplex(.dual).solve(lp)
            let audited = try await Simplex(.dual).solve(lp, context: context)
            solved += 1
            if plain.postsolveRepairs == 0 && (audited.status != plain.status || audited.primal != plain.primal || audited.dual != plain.dual) {
                named.append("s\(s): \(audited.status)")
            }
            guard plain.status == .optimal, plain.postsolveChecks == 1, plain.postsolveRepairs == 0 else { continue }
            guard plain.postsolveViolation == nil else { carried += 1; continue }
            // The first step whose turned dual starts a second solve.
            let count = Presolve.run(lp, tolerances: .default, mode: .full).stepCount
            for k in 0..<count {
                var hooked = Simplex(.dual)
                hooked.presolveOptions.postsolveFault = .flipDual(step: k)
                guard try await hooked.solve(lp).postsolveRepairs == 1 else { continue }
                faults += 1
                if Self.named(try await hooked.solve(lp, context: context)) != nil { break }
                unnamed.append("s\(s), step \(k)")
                break
            }
        }
        print("DEF-01 the audit on other seeds: \(solved) solves, \(carried) with a carried miss, a step named for nothing \(named); \(faults) turned duals, not named \(unnamed)")
        #expect(solved == 125 && carried >= 1 && faults >= 60 && named.isEmpty && unnamed.isEmpty, "\(carried), \(faults), \(named), \(unnamed)")
    }

    // MARK: - Turned duals

    /// An answer expanded through the steps from `k` on, beside the problem before step k.
    static func measured(_ pre: Presolve, beforeStep k: Int, _ answer: Reduced) -> (answer: MeasuredAnswer, quotients: PostsolveQuotients)? {
        guard let state = pre.snapshots?[k], let before = pre.rebuilt(beforeStep: k) else { return nil }
        let lp = pre.original
        let whole = CompiledLP(
            a: lp.a, c: state.c, c0: state.c0, sense: lp.sense, xl: state.xl, xu: state.xu, rl: state.rl, ru: state.ru,
            integerColumns: lp.integerColumns, names: lp.names, scaling: nil, transpose: lp.aT)
        let steps = pre.tail(fromStep: k, of: whole, columnActive: state.columnActive, rowActive: state.rowActive)
        let x = steps.expandPrimal(answer.x), y = steps.expandDual(answer.y)
        let basis = steps.expandBasis(answer.basis, duals: answer.y, primal: answer.x)
        let duals = before.rows.map { y[Int($0)] }
        return (
            MeasuredAnswer(
                of: before.problem, x: before.columns.map { x[Int($0)] }, y: duals, d: before.problem.reducedCosts(forDuals: duals),
                status: before.columns.map { basis.status[Int($0)] } + before.rows.map { basis.status[lp.n + Int($0)] },
                tolerances: .default),
            steps.postsolveQuotients.restricted(toColumns: before.columns, rows: before.rows)
        )
    }

    /// The step at which the fault of `faulty` shows: the first one from `k` down after which the answer misses
    /// more, at some place and beyond the allowance, than the answer of `pre`, the same presolve without the fault,
    /// misses there. This judge has the answer without the fault, which the replay has not.
    static func whereItShows(_ pre: Presolve, _ faulty: Presolve, from k: Int, _ answer: Reduced) -> Int? {
        for i in stride(from: k, through: 0, by: -1) {
            guard let right = measured(pre, beforeStep: i, answer)?.answer, let wrong = measured(faulty, beforeStep: i, answer) else { return nil }
            let lp = right.lp
            let misses = (0..<lp.n).map { right.miss(ofColumn: $0) } + (0..<lp.m).map { right.miss(ofRow: $0) }
            if lp.optimalityViolation(
                x: wrong.answer.x, y: wrong.answer.y, d: wrong.answer.d, status: wrong.answer.status, tolerances: .default,
                quotients: wrong.quotients,
                carried: CarriedMisses(excess: misses.map(\.excess), reducedCost: misses.map(\.reducedCost))) != nil {
                return i
            }
        }
        return nil
    }

    enum Faults: String, CaseIterable, Sendable {
        /// The 40 programs of the review's hook, under the default rules and under the branch and bound's.
        case hook, hookUnderTheMILPRules
        /// The 8 programs of the finding, 2596, 7124 and 100 of other seeds, over 0 to 8 decades, and 100 more
        /// (7300 and on) under the branch and bound's rules.
        case decades, decadesUnderTheMILPRules
    }

    /// The defense is not blind for it: the dual that a step restores, turned, is named at the step where it
    /// shows, on every program. Before the repair the replay did so on the first three families, and named an
    /// innocent step on two programs of the fourth (7321, 7347), for every fault of a step before it.
    ///
    /// The reduced problem is solved alone here (`ReviewDEF01Group.reducedAnswer`, with the reduced costs of that
    /// solve's answer), and an answer that it does not hold for is left out. So the answers that miss it by more than
    /// the tolerance are not in here. A fault beside one of those is in `theAuditNamesNoStepForWhatWasCarried`, which
    /// solves as a caller does (2596, step 3), and in `aTurnedDualThatIsMadeOfAMissIsNamed`.
    @Test(arguments: Faults.allCases) func aTurnedDualIsNamedWhereItShows(family: Faults) async throws {
        let isMILP = family == .hookUnderTheMILPRules || family == .decadesUnderTheMILPRules
        let programs: [CompiledLP]
        switch family {
        case .hook, .hookUnderTheMILPRules:
            programs = (0..<40).map { ReviewDEF01GroupOwedFindingTests.instance($0, milp: isMILP).lp }
        case .decades:
            programs = ([199, 220, 322, 499, 721, 745, 748, 871, 2596, 7124] + (7_000..<7_100)).map { G.healthy($0).lp.relaxed() }
        case .decadesUnderTheMILPRules:
            programs = (7_300..<7_400).map { G.healthy($0).lp.relaxed() }
        }
        var options = isMILP ? Presolve.Options(rules: .milp) : Presolve.Options()
        options.keepsSnapshots = true
        var shown = 0, atIt = 0, nowhere = 0
        var wrong: [String] = []
        for (at, lp) in programs.enumerated() {
            let pre = Presolve.run(lp, tolerances: .default, mode: .full, options: options)
            guard pre.snapshots != nil, pre.unboundedColumn == nil, let answer = try await G.reducedAnswer(pre) else { continue }
            guard pre.reduced.optimalityViolation(
                x: answer.x, y: answer.y, d: answer.d, status: answer.basis.status, tolerances: .default) == nil
            else { continue }
            for k in 0..<pre.stepCount where Presolve.restoredDualRow(of: pre.steps[k]) != nil {
                var faulty = pre
                faulty.postsolveFault = .flipDual(step: k)
                let expected = Self.whereItShows(pre, faulty, from: k, answer)
                let found = faulty.auditedExpand(x: answer.x, y: answer.y, d: answer.d, basis: answer.basis)
                if expected != nil { shown += 1 } else { nowhere += 1 }
                if found?.index == expected {
                    if expected != nil { atIt += 1 }
                } else {
                    wrong.append("program \(at), step \(k) (\(G.kind(pre.steps[k]))): shows at \(expected.map(String.init) ?? "none"), named \(found.map { String($0.index) } ?? "none")")
                }
            }
        }
        print("DEF-01 turned duals, \(family.rawValue): \(shown) show, named where they show \(atIt); \(nowhere) show nowhere; not as expected \(wrong)")
        let least = [Faults.hook: 230, .hookUnderTheMILPRules: 30, .decades: 500, .decadesUnderTheMILPRules: 200][family]!
        #expect(shown >= least && wrong.isEmpty, "\(shown) show, \(wrong)")
    }

    /// The presolve with step `k` recorded wrong: a value moved by a part in 1024, a forcing row at its other side,
    /// a duplicate row's dual left on the other row, a ratio off by a part in 1024. `nil` for the other steps.
    static func broken(_ pre: Presolve, _ k: Int) -> Presolve? {
        func moved(_ value: Double) -> Double { value.isFinite ? value + max(1, abs(value)) / 1024 : value }
        var steps = pre.steps
        switch steps[k] {
        case .fixedColumn(let j, let value): steps[k] = .fixedColumn(column: j, value: moved(value))
        case .emptyColumn(let j, let value, let status): steps[k] = .emptyColumn(column: j, value: moved(value), status: status)
        case .dominatedColumn(let j, let value, let atUpper): steps[k] = .dominatedColumn(column: j, value: moved(value), atUpper: atUpper)
        case .forcingRow(let i, let atUpper, let columns): steps[k] = .forcingRow(row: i, atUpper: !atUpper, columns: columns)
        case .slackColumn(let j, let i, let a, let lower, let upper, let rowLower, let rowUpper):
            steps[k] = .slackColumn(
                column: j, row: i, coefficient: a, lower: moved(lower), upper: moved(upper), rowLower: rowLower, rowUpper: rowUpper)
        case .freeColumnSingleton(let j, let i, let a, let cost, let rhs):
            steps[k] = .freeColumnSingleton(column: j, row: i, coefficient: a, cost: cost, rhs: moved(rhs))
        case .duplicateRow(let kept, let removed, let ratio, let lower, let upper):
            steps[k] = .duplicateRow(kept: kept, removed: removed, ratio: ratio, lowerFromRemoved: !lower, upperFromRemoved: !upper)
        case .mergedColumn(let kept, let removed, let ratio, let l, let u, let rl, let ru):
            steps[k] = .mergedColumn(
                kept: kept, removed: removed, ratio: moved(ratio), keptLower: l, keptUpper: u, removedLower: rl, removedUpper: ru)
        case .singletonRow, .emptyRow, .redundantRow, .relaxedRowSide, .doubleton: return nil
        }
        var values = [Double](repeating: 0, count: pre.original.n)
        for step in steps {
            switch step {
            case .fixedColumn(let j, let v), .emptyColumn(let j, let v, _), .dominatedColumn(let j, let v, _): values[j] = v
            case .forcingRow(_, _, let columns): for one in columns { values[one.column] = one.value }
            default: break
            }
        }
        var wrong = Presolve(
            outcome: pre.outcome, original: pre.original, reduced: pre.reduced, columnOrigin: pre.columnOrigin,
            rowOrigin: pre.rowOrigin, steps: steps, removedValue: values, unboundedColumn: nil, unboundedDirection: 0)
        wrong.snapshots = pre.snapshots
        return wrong
    }

    /// The same of other faults than a turned dual: every step of 100 programs over 0 to 8 decades recorded wrong, one
    /// at a time. Before the repair the replay named an innocent step on one program (7297), for every step before it.
    @Test(arguments: 0..<4) func aStepRecordedWrongIsNamedWhereItShows(chunk: Int) async throws {
        var options = Presolve.Options()
        options.keepsSnapshots = true
        var shown = 0
        var wrong: [String] = []
        for s in stride(from: 7_200 + chunk, to: 7_300, by: 4) {
            let pre = Presolve.run(G.healthy(s).lp.relaxed(), tolerances: .default, mode: .full, options: options)
            guard pre.snapshots != nil, pre.unboundedColumn == nil, let answer = try await G.reducedAnswer(pre) else { continue }
            guard pre.reduced.optimalityViolation(
                x: answer.x, y: answer.y, d: answer.d, status: answer.basis.status, tolerances: .default) == nil
            else { continue }
            for k in 0..<pre.stepCount {
                guard let faulty = Self.broken(pre, k) else { continue }
                let expected = Self.whereItShows(pre, faulty, from: k, answer)
                let found = faulty.auditedExpand(x: answer.x, y: answer.y, d: answer.d, basis: answer.basis)
                if expected != nil { shown += 1 }
                if found?.index != expected {
                    wrong.append("s\(s), step \(k) (\(G.kind(pre.steps[k]))): shows at \(expected.map(String.init) ?? "none"), named \(found.map { String($0.index) } ?? "none")")
                }
            }
        }
        print("DEF-01 steps recorded wrong, chunk \(chunk): \(shown) show; not as expected \(wrong)")
        #expect(shown >= 200 && wrong.isEmpty, "\(shown) show, \(wrong)")
    }

    // MARK: - The numbers written out

    static func lp(_ rows: [[Double]], c: [Double], xl: [Double], xu: [Double], rl: [Double], ru: [Double]) -> CompiledLP {
        var colStart = [0], rowIndex: [Int32] = [], values: [Double] = []
        for j in c.indices {
            for (i, row) in rows.enumerated() where row[j] != 0 {
                rowIndex.append(Int32(i))
                values.append(row[j])
            }
            colStart.append(values.count)
        }
        return CompiledLP(
            a: SparseCSC(rows: Int32(rows.count), cols: Int32(c.count), colStart: colStart, rowIndex: rowIndex, values: values),
            c: c, xl: xl, xu: xu, rl: rl, ru: ru)
    }

    static func presolved(_ lp: CompiledLP, _ rules: Presolve.Options.Rules) -> Presolve {
        var options = Presolve.Options(rules: rules)
        options.keepsSnapshots = true
        return Presolve.run(lp, tolerances: .default, mode: .full, options: options)
    }

    /// The steps of `pre` said to have been recorded on another problem, `lp`, on which they are wrong.
    static func recorded(_ pre: Presolve, on lp: CompiledLP) -> Presolve {
        var wrong = Presolve(
            outcome: .reduced, original: lp, reduced: pre.reduced, columnOrigin: pre.columnOrigin, rowOrigin: pre.rowOrigin,
            steps: pre.steps, removedValue: [Double](repeating: 0, count: lp.n), unboundedColumn: nil, unboundedDirection: 0)
        wrong.snapshots = pre.snapshots.map { states in
            states.map {
                Presolve.Snapshot(
                    xl: $0.xl, xu: $0.xu, c: lp.c, c0: $0.c0, rl: lp.rl, ru: lp.ru, columnActive: $0.columnActive,
                    rowActive: $0.rowActive, rule: $0.rule)
            }
        }
        return wrong
    }

    /// z costs nothing and leaves `x + y − 1e6·z ≥ 1` alone at 0 (rule P4). The reduced answer has the dual −5e-8 on
    /// that row, basic and half a tolerance off 0: z comes back with the reduced cost −0.05. That is not its step's
    /// doing. The same step on a z that pays 0.01 is wrong, and named beside the same answer.
    @Test func aWrongSignBehindADominatedColumnIsNotItsStepsDoing() throws {
        func problem(payingFor z: Double) -> CompiledLP {
            Self.lp([[1, 1, -1e6], [1, 2, 0]], c: [1, 1, z], xl: [0, 0, 0], xu: [10, 10, 5], rl: [1, 6], ru: [.infinity, .infinity])
        }
        let pre = Self.presolved(problem(payingFor: 0), .dominatedColumns)
        try #require(pre.stepCount == 1 && pre.reduced.n == 2 && pre.reduced.m == 2)
        let y = [-5e-8, 0.5]
        let basis = Basis(status: [.atLower, .basic, .basic, .atLower], basic: [1, 2])
        let d = pre.reduced.reducedCosts(forDuals: y)
        #expect(pre.auditedExpand(x: [0, 3], y: y, d: d, basis: basis) == nil)
        let wrong = Self.recorded(pre, on: problem(payingFor: -0.01)).auditedExpand(x: [0, 3], y: y, d: d, basis: basis)
        #expect(wrong?.index == 0 && wrong?.rule == .dominatedColumns && (wrong?.violation.dual ?? 0) > 0.05, "\(String(describing: wrong))")
    }

    /// z costs nothing and only helps in `x + y + 1e6·z ≥ 1` (rule P4: it goes to its upper bound, 5). The reduced
    /// answer has the dual 5e-8 on that row, basic, so z has the reduced cost −0.05, of the right sign at 5. A step that puts
    /// z at 4.9 is wrong: no bound explains that reduced cost, though the step was handed all of it.
    @Test func aColumnThatIsPutOffItsBoundIsNamedBesideAMiss() throws {
        let problem = Self.lp([[1, 1, 1e6], [1, 2, 0]], c: [1, 1, 0], xl: [0, 0, 0], xu: [10, 10, 5], rl: [1, 6], ru: [.infinity, .infinity])
        let pre = Self.presolved(problem, .dominatedColumns)
        try #require(pre.stepCount == 1 && pre.reduced.n == 2 && pre.reduced.m == 2)
        let y = [5e-8, 0.5]
        let basis = Basis(status: [.atLower, .basic, .basic, .atLower], basic: [1, 2])
        let d = pre.reduced.reducedCosts(forDuals: y)
        #expect(pre.expandPrimal([0, 3]) == [0, 3, 5])
        #expect(pre.auditedExpand(x: [0, 3], y: y, d: d, basis: basis) == nil)
        var wrong = Presolve(
            outcome: .reduced, original: problem, reduced: pre.reduced, columnOrigin: pre.columnOrigin, rowOrigin: pre.rowOrigin,
            steps: [.dominatedColumn(column: 2, value: 4.9, atUpper: true)], removedValue: [0, 0, 4.9], unboundedColumn: nil,
            unboundedDirection: 0)
        wrong.snapshots = pre.snapshots
        #expect(wrong.auditedExpand(x: [0, 3], y: y, d: d, basis: basis)?.index == 0)
    }

    /// `1000·x + y ≤ 10` holds for every x ≤ 0 and y ≤ 10 (rule P2). The reduced answer has x half a tolerance beyond its
    /// bound: the row comes back missed by 5e-5, fifty times what it is allowed. That is not its step's doing. The
    /// same step on `1000·x + y ≤ 9` is wrong, and named beside the same answer.
    @Test func aRowBehindAValueBeyondItsBoundIsNotItsStepsDoing() throws {
        func problem(_ side: Double) -> CompiledLP {
            Self.lp([[1000, 1]], c: [-1, -1], xl: [-1, 0], xu: [0, 10], rl: [-.infinity], ru: [side])
        }
        let pre = Self.presolved(problem(10), .redundantRows)
        try #require(pre.stepCount == 1 && pre.reduced.n == 2 && pre.reduced.m == 0)
        let basis = Basis(status: [.atUpper, .atUpper], basic: [])
        #expect(pre.auditedExpand(x: [5e-8, 10], y: [], d: [-1, -1], basis: basis) == nil)
        let wrong = Self.recorded(pre, on: problem(9)).auditedExpand(x: [5e-8, 10], y: [], d: [-1, -1], basis: basis)
        #expect(wrong?.index == 0 && wrong?.rule == .redundantRows && (wrong?.violation.primal ?? 0) > 1, "\(String(describing: wrong))")
    }

    /// `0.1·x + 0.3·z ≥ 30000000000001.1` with z fixed at 1e14 leaves `0.1·x ≥ 1.1015625`, which knows its side to four units
    /// of 2⁻⁸ and what the product rounds away: the rule for singleton rows gives x that much less, and at x's end
    /// the working row is missed by 0.0167. That is not the postsolve's doing. The step's dual turned is, and a bound
    /// that no rounding explains is the rule's.
    @Test func aSideLeftOfLargeTermsIsNotItsStepsDoing() throws {
        let problem = Self.lp([[0.1, 0.3]], c: [1, 0], xl: [0, 1e14], xu: [.infinity, 1e14], rl: [30000000000001.1], ru: [.infinity])
        let pre = Self.presolved(problem, [.fixedColumns, .singletonRows])
        try #require(pre.stepCount == 2 && pre.reduced.n == 1 && pre.reduced.m == 0)
        let end = pre.reduced.xl[0]
        let missed = 1.1015625 - 0.1 * end
        #expect(missed > 0.0156 && missed < 0.02, "\(missed)")
        let basis = Basis(status: [.atLower], basic: [])
        #expect(pre.auditedExpand(x: [end], y: [], d: [1], basis: basis) == nil)
        var turned = pre
        turned.postsolveFault = .flipDual(step: 1)
        #expect(turned.auditedExpand(x: [end], y: [], d: [1], basis: basis)?.index == 1)
        // The same row, said to have given x the bound 9.
        let reduced = Self.lp([], c: [1], xl: [9], xu: [.infinity], rl: [], ru: [])
        var far = Presolve(
            outcome: .reduced, original: problem, reduced: reduced, columnOrigin: pre.columnOrigin, rowOrigin: pre.rowOrigin,
            steps: pre.steps, removedValue: [0, 1e14], unboundedColumn: nil, unboundedDirection: 0)
        far.snapshots = pre.snapshots
        far.snapshots![2] = Presolve.Snapshot(
            xl: [9, 1e14], xu: pre.snapshots![2].xu, c: pre.snapshots![2].c, c0: pre.snapshots![2].c0, rl: pre.snapshots![2].rl,
            ru: pre.snapshots![2].ru, columnActive: pre.snapshots![2].columnActive, rowActive: pre.snapshots![2].rowActive, rule: [])
        #expect(far.auditedExpand(x: [9], y: [], d: [1], basis: basis)?.index == 1)
    }

    /// `2·x ≥ 1` becomes x ≥ 0.5, and x is 3 and basic in `x + z = 3`. The reduced answer has the dual 0.999 for 1 there, so
    /// x has the reduced cost 0.001, which the row takes: it comes back with the dual 0.0005 and a slack of 5.
    /// That is not its step's doing. The same dual turned leaves x with 0.002, twice what the step was handed, and is:
    /// without the reduced answer's miss there is no dual to turn.
    @Test func aTurnedDualThatIsMadeOfAMissIsNamed() throws {
        let problem = Self.lp([[2, 0], [1, 1]], c: [1, 5], xl: [0, 0], xu: [10, 1], rl: [1, 3], ru: [.infinity, 3])
        let pre = Self.presolved(problem, .singletonRows)
        try #require(pre.stepCount == 1 && pre.reduced.n == 2 && pre.reduced.m == 1 && pre.reduced.xl[0] == 0.5)
        let basis = Basis(status: [.basic, .atLower, .fixed], basic: [0])
        #expect(pre.auditedExpand(x: [3, 0], y: [0.999], d: [0, 4, 0.999], basis: basis) == nil)
        var turned = pre
        turned.postsolveFault = .flipDual(step: 0)
        let found = turned.auditedExpand(x: [3, 0], y: [0.999], d: [0, 4, 0.999], basis: basis)
        #expect(found?.index == 0 && found?.rule == .singletonRows, "\(String(describing: found))")
    }

    /// z = a + b of two equal columns, at most 0, in `10000·z + w = 1` (rule P8). The reduced answer has z half a
    /// tolerance beyond 0; the split puts a and b on 0, and the row comes back missed by 5e-4. That is not its
    /// step's doing.
    @Test func whatASplitCutsOffIsNotItsStepsDoing() throws {
        let problem = Self.lp([[1e4, 1e4, 1]], c: [-1, -1, 0], xl: [-1, -2, 0], xu: [0, 0, 5], rl: [1], ru: [1])
        let pre = Self.presolved(problem, .duplicateColumns)
        try #require(pre.stepCount == 1 && pre.reduced.n == 2 && pre.reduced.m == 1)
        let basis = Basis(status: [.atUpper, .basic, .fixed], basic: [1])
        #expect(pre.auditedExpand(x: [5e-8, 1 - 5e-4], y: [0], d: [-1, 0, 0], basis: basis) == nil)
        // Beyond the bound by more than the measure allows the reduced answer, nothing is replayed.
        #expect(pre.auditedExpand(x: [2e-7, 1 - 2e-3], y: [0], d: [-1, 0, 0], basis: basis) == nil)
    }
}
