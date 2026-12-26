// The ends that presolve rules compute and hand on: what they are known to, and when a run
// that handed such ends on may answer "infeasible" (`PresolveVerdict.swift`). The repair of
// `aBoundHandedOnBehindASmallRatioDoesNotMakeAModelInfeasible` (`DoubletonRepairFindingTests`),
// `aSideKnownToItsLastDigitsOnlyDoesNotMakeAModelInfeasible` (`PresolveGrowthRepairFindingTests`)
// and three tests of `PresolveGrowthRepairFindingSearchTests`. Both directions: a model with a
// point is not called infeasible, and one without a point still is.

import Foundation
import Testing
@testable import ZTronLPCore
import ZTronLPSimplex
import ZTronLPTestSupport
@testable import ZTronLPBranchAndBound

@Suite struct HandedOnEndsTests {
    typealias Rules = Presolve.Options.Rules
    static let inf = Double.infinity

    /// The runs a verdict is asked of: the default of an LP, that with the doubleton
    /// equations, the default of the search, and the reducing search's with and without the
    /// doubleton equations.
    static let sets: [(name: String, mode: Presolve.Mode, rules: Rules)] = [
        ("default", .full, .all), ("default with doubletons", .full, Rules.all.union(.doubletonEquations)),
        ("default search", .boundsOnly, .all),
        (".reduce", .reduceMILP, .milp), (".reduce without doubletons", .reduceMILP, Rules.milp.subtracting(.doubletonEquations)),
    ]

    static func model(
        _ rows: [[Double]], rl: [Double], ru: [Double], c: [Double], xl: [Double], xu: [Double], integer: [Int32] = []
    ) -> CompiledLP {
        let entries = rows.enumerated().flatMap { i, row in
            row.enumerated().filter { $0.element != 0 }.map { (row: i, col: $0.offset, value: $0.element) }
        }
        return CompiledLP(
            a: SparseCSC.fromTriplets(rows: rows.count, cols: c.count, entries), c: c, c0: 0, sense: .minimize,
            xl: xl, xu: xu, rl: rl, ru: ru, integerColumns: integer)
    }

    static func reason(_ pre: Presolve) -> String? {
        if case .infeasible(let reason) = pre.outcome { return reason }
        return nil
    }

    // MARK: - Models with a point

    /// The generator of the review of MPR-03 that found the six models of §13.17 item 76: five
    /// to nine continuous columns, two to four equations `x_a + q·x_b = p` along a path
    /// through some of them with |q| up to 10^decades, three to six more rows, and bounds, all
    /// made around one point and rounded to doubles.
    static func planted(_ seed: UInt64, decades: Double) -> CompiledLP {
        var g = SeededGenerator(seed: seed &* 1_000_003 &+ 0xA11CE)
        let n = g.integer(in: 5...9)
        var at = (0..<n).map { _ in (g.uniform(in: -5...5) * 1000).rounded() / 1000 }
        var width = [Double](repeating: 1, count: n)
        var rows: [[Double]] = [], rl: [Double] = [], ru: [Double] = []
        let length = g.integer(in: 2...4)
        var path = Array(0..<n)
        for i in stride(from: n - 1, to: 0, by: -1) { path.swapAt(i, g.integer(in: 0...i)) }
        for t in 0..<length {
            let a = path[t], b = path[t + 1]
            let q = (g.chance(0.5) ? 1.0 : -1) * (pow(10, g.uniform(in: 0...decades)) * 100).rounded() / 100
            let p = ((at[a] + q * at[b]) * 1000).rounded() / 1000
            var row = [Double](repeating: 0, count: n)
            (row[a], row[b]) = (1, q)
            at[a] = p - q * at[b]
            rows.append(row)
            rl.append(p)
            ru.append(p)
            if g.chance(0.5) { width[a] = Swift.max(1, abs(q)) }
        }
        // The values along the path were set one after the other: again, from its end.
        for t in (0..<length).reversed() { at[path[t]] = rl[t] - rows[t][path[t + 1]] * at[path[t + 1]] }
        for _ in 0..<g.integer(in: 3...6) {
            var row = [Double](repeating: 0, count: n)
            for j in 0..<n where g.chance(0.5) { row[j] = (g.uniform(in: -5...5) * 10).rounded() / 10 }
            let v = zip(row, at).reduce(0) { $0 + $1.0 * $1.1 }
            rows.append(row)
            rl.append(g.chance(0.3) ? v - g.uniform(in: 0...3) : -inf)
            ru.append(v + (g.chance(0.5) ? 0 : g.uniform(in: 0...3)))
        }
        let xl = (0..<n).map { at[$0] - width[$0] * (g.chance(0.3) ? 0 : g.uniform(in: 0...4)) }
        let xu = (0..<n).map { at[$0] + width[$0] * g.uniform(in: 0.1...4) }
        let c = (0..<n).map { _ in (g.uniform(in: -5...5) * 10).rounded() / 10 }
        return model(rows, rl: rl, ru: ru, c: c, xl: xl, xu: xu)
    }

    /// The defect: of 1,600 planted models 6 were called infeasible with the doubleton
    /// equations in mode `.full`, 7 with `.reduce`, 2 without the equations.
    @Test(arguments: [3.0, 4, 5, 6]) func noPlantedModelIsCalledInfeasible(decades: Double) {
        var called: [String] = []
        for seed in 0..<400 as Range<UInt64> {
            let lp = Self.planted(seed, decades: decades)
            for set in Self.sets {
                let pre = Presolve.run(lp, mode: set.mode, options: .init(rules: set.rules))
                if let reason = Self.reason(pre) { called.append("seed \(seed), \(set.name): \(reason)") }
            }
        }
        #expect(called.isEmpty, "\(called)")
    }

    /// The same asked of the search: what the presolve leaves of a planted model is not called
    /// infeasible by the engine either. (Seed 307 at 1e6 was: a doubleton equation gave a
    /// column at 1.96e11 a lower end one unit in the last place, 3e-5, further in than its row
    /// did.)
    @Test(arguments: [3.0, 4, 5, 6])
    func theReducingSearchDoesNotCallAPlantedModelInfeasible(decades: Double) async throws {
        var called: [UInt64] = []
        for seed in 0..<400 as Range<UInt64> {
            let answer = try await BranchAndBound(engine: Simplex(.dual), presolve: .reduce, deterministic: true)
                .solve(Self.planted(seed, decades: decades), context: SolveContext())
            if answer.status == .infeasible { called.append(seed) }
        }
        #expect(called.isEmpty, "seeds \(called)")
    }

    /// The defect in the default LP presolve, four ways: the side that x_1 = 2 leaves for x_0
    /// is known to 1.5e-11, over 1e-5, against a limit of x_0 that is its bound or a row
    /// after it, at 2 and at 2,000,004 (where 1.4e-6 is within 1e-10 of x_0, and still more than
    /// two ends may cross by).
    @Test(arguments: [false, true], [false, true])
    func theDefaultLPSolveDoesNotJudgeByDigitsTheRowDoesNotHave(large: Bool, limitIsARow: Bool) async throws {
        let (b, limit) = large ? (159538.00004, 2_000_004.0) : (159518.00002, 2.0)
        let lp = Self.model(
            [[1e-5, 79759, 0], [1, 0, 0], [1, 0, 1]], rl: [b, -Self.inf, 1], ru: [b, limitIsARow ? limit : Self.inf, Self.inf],
            c: [1, 0, 1], xl: [0, 2, 0], xu: [limitIsARow ? 2 * limit : limit, 2, 5])
        let violation = lp.maxViolation(at: [limit, 2, 0])
        try #require(violation.bounds == 0 && violation.rows <= 3e-11, "\(violation)")
        #expect(Self.reason(Presolve.run(lp)) == nil)
        // (The engines alone answer "infeasible" at 2: `theEngineFindsThePointOfACancelledRow`.)
        for method in [Simplex.Method.primal, .dual] {
            let answer = try await Simplex(method).solve(lp, context: SolveContext())
            #expect(answer.status == .optimal, "\(method): \(answer.status)")
            // (4 units in the last place of 159518 are 1.2e-5 of x_0.)
            #expect(abs((answer.objectiveValue ?? .nan) - limit) <= 2e-5, "\(method): \(String(describing: answer.objectiveValue))")
        }
    }

    static let smallCancellation = model(
        [[1, 1e6, 0], [1e5, 0, 1]], rl: [1_000_000.3, 30000], ru: [1_000_000.3, 30000], c: [1, 0, 1], xl: [0, 1, 0],
        xu: [5, 1, 5])

    /// The defect where no step alone is coarse: x_0 is left of 1000000.3 − 1000000, known to
    /// 5e-10 and fixed at 0.30000000004656613, and in the next row, times 1e5, that leaves
    /// −4.7e-6 for x_2 ≥ 0. At (0.3, 1, 0) both rows hold to the last digit.
    @Test func aSmallCancellationTimesALargeEntryIsNoProof() throws {
        let lp = Self.smallCancellation
        let violation = lp.maxViolation(at: [0.3, 1, 0])
        try #require(violation.bounds == 0 && violation.rows <= 1e-10, "\(violation)")
        try isCalledInfeasibleByNoRuleSet(lp)
    }

    /// The same through rule P8 (190 of 60,000 small models with two parallel columns at 1e6
    /// to 1e10): x_0 and x_1 become one column with the lower end 10000000000.009 −
    /// 10000000000 = 0.0090008, and row 1 leaves 0.009 for it. A unit in the last place of
    /// x_0 is 1.9e-6.
    @Test func theEndOfAMergedColumnIsNoProof() throws {
        let lp = Self.model(
            [[0, 0, 2], [1, 1, 0]], rl: [-Self.inf, -Self.inf], ru: [5.8, 0.009], c: [-2, -2, 1],
            xl: [10_000_000_000.009, -10_000_000_000, 2.9], xu: [Self.inf, Self.inf, 3])
        let violation = lp.maxViolation(at: [10_000_000_000.009, -10_000_000_000, 2.9])
        try #require(violation.bounds == 0 && violation.rows <= 8e-7, "\(violation)")
        try isCalledInfeasibleByNoRuleSet(lp)
    }

    /// No rule set calls `lp` infeasible, though the passes of the default LP presolve come to
    /// a contradiction, which was the answer.
    private func isCalledInfeasibleByNoRuleSet(_ lp: CompiledLP) throws {
        var workspace = PresolveWorkspace(lp, tolerances: .default, mode: .full)
        guard case .infeasible? = workspace.runPasses(stop: { false }) else {
            Issue.record("the passes find no contradiction")
            return
        }
        for set in Self.sets {
            let reason = Self.reason(Presolve.run(lp, mode: set.mode, options: .init(rules: set.rules)))
            #expect(reason == nil, "\(set.name): \(String(describing: reason))")
        }
    }

    /// What is handed on where the presolve's own numbers contradict each other and the
    /// model's do not: the problem as it was given, in each mode with what the mode promises.
    @Test func theProblemIsThenHandedOnAsItWasGiven() throws {
        let lp = Self.smallCancellation
        for set in Self.sets {
            let options = Presolve.Options(rules: set.rules)
            var workspace = PresolveWorkspace(lp, tolerances: .default, mode: set.mode, options: options)
            guard case .infeasible? = workspace.runPasses(stop: { false }) else {
                // Re-read on 2026-12-24 (specification v0.2 §13.17, item 92). Before: the passes
                // came to a contradiction in every set, and a set without one was an issue here.
                // Since rule M1 moves an end out by what it is not known to, the passes of the
                // default search find none on this model: there the presolve has nothing to take
                // back, says nothing against the model and keeps its point.
                // Re-read on 2026-12-24 once more (§13.17, item 96), for mode `.reduceMILP`. Before: its
                // passes came to the contradiction too, and the problem was handed on as it was given,
                // which the expectations at the end of this loop asked for. Since that mode hands an end
                // on with what it is not known to, as the default search does, its passes find none:
                // they solve the model, no column is left, and the point that comes back is the model's
                // own, (0.3, 1, 0).
                if set.mode == .reduceMILP {
                    let pre = Presolve.run(lp, mode: set.mode, options: options)
                    #expect(Self.reason(pre) == nil, "\(set.name): \(pre.outcome)")
                    #expect(pre.reduced.n == 0, "\(set.name): \(pre.reduced.n) columns are left")
                    if pre.reduced.n == 0 {
                        let point = pre.expandPrimal([])
                        #expect(point.count == 3 && zip(point, [0.3, 1, 0]).allSatisfy { abs($0 - $1) <= 1e-12 }, "\(set.name): \(point)")
                    }
                    continue
                }
                guard set.mode == .boundsOnly else {
                    Issue.record("\(set.name): the passes find no contradiction")
                    continue
                }
                let pre = Presolve.run(lp, mode: set.mode, options: options)
                #expect(Self.reason(pre) == nil, "\(set.name): \(pre.outcome)")
                #expect(pre.columnOrigin == [0, 1, 2], "\(set.name)")
                if pre.columnOrigin == [0, 1, 2] {
                    for (j, value) in [0.3, 1, 0].enumerated() {
                        #expect(pre.reduced.xl[j] <= value && value <= pre.reduced.xu[j], "\(set.name), column \(j)")
                    }
                }
                continue
            }
            let pre = Presolve.run(lp, mode: set.mode, options: options)
            #expect(pre.outcome == .reduced && pre.isIdentityMapping, "\(set.name): \(pre.outcome)")
            #expect(pre.columnOrigin == [0, 1, 2] && pre.rowOrigin == [0, 1], "\(set.name)")
            #expect(pre.reduced.xl == lp.xl && pre.reduced.xu == lp.xu, "\(set.name)")
            #expect(pre.reduced.rl == lp.rl && pre.reduced.ru == lp.ru, "\(set.name)")
            #expect(pre.hasDualPostsolve == (set.mode != .reduceMILP), "\(set.name)")
            #expect((pre.cliqueTable != nil) == (set.mode == .reduceMILP), "\(set.name)")
            #expect(pre.expandPrimal([0.3, 1, 0]) == [0.3, 1, 0], "\(set.name)")
        }
    }

    /// The corrected twin of `theProblemIsThenHandedOnAsItWasGiven` for mode `.reduceMILP`, whose
    /// passes find no contradiction on that test's model since the repair of §13.17 item 96: on the
    /// model of `theEndOfAMergedColumnIsNoProof` they still do (a row left without a column asks for
    /// 0 ≤ −7.8e-7), and what is handed on is the problem as it was given, with what the mode
    /// promises. Measured on 2026-12-24: 41 of 36,000 runs on the planted models of this file end so.
    @Test func whereTheReducingPassesStillContradictThemselvesTheProblemIsHandedOnAsItWasGiven() throws {
        let lp = Self.model(
            [[0, 0, 2], [1, 1, 0]], rl: [-Self.inf, -Self.inf], ru: [5.8, 0.009], c: [-2, -2, 1],
            xl: [10_000_000_000.009, -10_000_000_000, 2.9], xu: [Self.inf, Self.inf, 3])
        for set in Self.sets where set.mode == .reduceMILP {
            let options = Presolve.Options(rules: set.rules)
            var workspace = PresolveWorkspace(lp, tolerances: .default, mode: set.mode, options: options)
            guard case .infeasible? = workspace.runPasses(stop: { false }) else {
                Issue.record("\(set.name): the premise: the passes find no contradiction")
                continue
            }
            let pre = Presolve.run(lp, mode: set.mode, options: options)
            #expect(pre.outcome == .reduced && pre.isIdentityMapping, "\(set.name): \(pre.outcome)")
            #expect(pre.columnOrigin == [0, 1, 2] && pre.rowOrigin == [0, 1], "\(set.name)")
            #expect(pre.reduced.xl == lp.xl && pre.reduced.xu == lp.xu, "\(set.name)")
            #expect(pre.reduced.rl == lp.rl && pre.reduced.ru == lp.ru, "\(set.name)")
            #expect(!pre.hasDualPostsolve && pre.cliqueTable != nil, "\(set.name)")
            let point = [10_000_000_000.009, -10_000_000_000, 2.9]
            #expect(pre.expandPrimal(point) == point, "\(set.name)")
        }
    }

    // MARK: - Models without one

    /// `lp` with one side or bound moved by 1e-9 to 10 of its size.
    static func moved(_ lp: CompiledLP, _ seed: UInt64) -> CompiledLP {
        var g = SeededGenerator(seed: seed &* 7_919 &+ 0xB0B)
        var (xl, xu, rl, ru) = (lp.xl, lp.xu, lp.rl, lp.ru)
        let amount = pow(10, g.uniform(in: -9...1))
        if g.chance(0.6) {
            let i = g.integer(in: 0...(lp.m - 1))
            if rl[i] == ru[i] {
                let by = (g.chance(0.5) ? 1.0 : -1) * amount * Swift.max(1, abs(ru[i]))
                (rl[i], ru[i]) = (rl[i] + by, ru[i] + by)
            } else if rl[i].isFinite && (ru[i] == inf || g.chance(0.5)) {
                rl[i] += amount * Swift.max(1, abs(rl[i]))
                ru[i] = Swift.max(rl[i], ru[i])
            } else {
                ru[i] -= amount * Swift.max(1, abs(ru[i]))
                rl[i] = Swift.min(rl[i], ru[i])
            }
        } else {
            let j = g.integer(in: 0...(lp.n - 1))
            if g.chance(0.5) {
                xl[j] += amount * Swift.max(1, abs(xl[j]))
                xu[j] = Swift.max(xl[j], xu[j])
            } else {
                xu[j] -= amount * Swift.max(1, abs(xu[j]))
                xl[j] = Swift.min(xl[j], xu[j])
            }
        }
        return CompiledLP(a: lp.a, c: lp.c, c0: 0, sense: .minimize, xl: xl, xu: xu, rl: rl, ru: ru, integerColumns: [])
    }

    /// The least t for which a point is within t·max(1, |side|) of every side and bound: an LP
    /// over the columns and t, solved without presolve.
    static func distance(_ lp: CompiledLP) async throws -> Double? {
        let n = lp.n
        var entries: [(row: Int, col: Int, value: Double)] = [], rl: [Double] = [], ru: [Double] = []
        func side(_ row: [(Int, Double)], _ value: Double, isLower: Bool) {
            guard value.isFinite else { return }
            let i = rl.count
            for (j, a) in row { entries.append((i, j, a)) }
            entries.append((i, n, (isLower ? 1 : -1) * Swift.max(1, abs(value))))
            rl.append(isLower ? value : -inf)
            ru.append(isLower ? inf : value)
        }
        for i in 0..<lp.m {
            let row = lp.aT.range(ofColumn: i).map { (Int(lp.aT.rowIndex[$0]), lp.aT.values[$0]) }
            side(row, lp.rl[i], isLower: true)
            side(row, lp.ru[i], isLower: false)
        }
        for j in 0..<n {
            side([(j, 1)], lp.xl[j], isLower: true)
            side([(j, 1)], lp.xu[j], isLower: false)
        }
        let elastic = CompiledLP(
            a: SparseCSC.fromTriplets(rows: rl.count, cols: n + 1, entries), c: [Double](repeating: 0, count: n) + [1],
            c0: 0, sense: .minimize, xl: [Double](repeating: -inf, count: n) + [0],
            xu: [Double](repeating: inf, count: n + 1), rl: rl, ru: ru, integerColumns: [])
        let answer = try await Simplex(.primal, presolve: false).solve(elastic, context: SolveContext())
        return answer.status == .optimal ? answer.primal?[n] : nil
    }

    /// The other direction: a planted model with one number moved so far that every point
    /// misses a side or a bound by 1e-5 of its size at least is answered "infeasible", by the
    /// presolve or by the search it hands the model to, and by the default LP solve where the
    /// engine alone can prove it.
    @Test func aModelWithoutAPointIsStillCalledInfeasible() async throws {
        var without = 0, byThePresolve = 0, byTheDefault = 0
        for decades in [3.0, 6] {
            for seed in 0..<200 as Range<UInt64> {
                let lp = Self.moved(Self.planted(seed, decades: decades), seed)
                guard let distance = try await Self.distance(lp), distance >= 1e-5 else { continue }
                without += 1
                if Self.reason(Presolve.run(lp, mode: .reduceMILP, options: .init(rules: .milp))) != nil { byThePresolve += 1 }
                let search = try await BranchAndBound(engine: Simplex(.dual), presolve: .reduce, deterministic: true)
                    .solve(lp, context: SolveContext())
                #expect(search.status == .infeasible, "seed \(seed), \(decades), \(distance): .reduce \(search.status)")
                let byDefault = try await BranchAndBound(deterministic: true).solve(lp, context: SolveContext())
                #expect(byDefault.status == .infeasible, "seed \(seed), \(decades), \(distance): \(byDefault.status)")
                let plain = try await Simplex(.dual).solve(lp, context: SolveContext())
                #expect(plain.status != .optimal, "seed \(seed), \(decades), \(distance): default LP \(plain.status)")
                if plain.status == .infeasible { byTheDefault += 1 }
            }
        }
        #expect(without >= 50 && byThePresolve >= 9 * without / 10, "\(without) models, \(byThePresolve) by the presolve")
        #expect(byTheDefault >= without - 1, "\(without) models, \(byTheDefault) by the default LP solve")
    }

    /// What the rows as given prove stands, with the words of the rule that found it, in
    /// every rule set: here x_0 ≤ 2 asks 0.1 of a row of 159518 that no point gives.
    @Test func whatTheRowsProveStandsWithItsReason() throws {
        let lp = Self.model(
            [[1e-5, 79759, 0], [1, 0, 1]], rl: [159518.1, 1], ru: [159518.1, Self.inf], c: [1, 0, 1], xl: [0, 2, 0],
            xu: [2, 2, 5])
        for set in Self.sets {
            let reason = Self.reason(Presolve.run(lp, mode: set.mode, options: .init(rules: set.rules)))
            #expect(reason?.contains("lower bound") == true, "\(set.name): \(String(describing: reason))")
        }
    }

    /// x_0 = 2·x_1 and x_0 = 2·x_2 + 1 over integer columns without bounds: only the first
    /// equation put into the second shows that no point holds both, propagation never does,
    /// and a search would branch without end. In whole numbers the verdict is the run's own;
    /// with a continuous column in the problem, whose end M1 computes, the second run says it
    /// again.
    @Test(arguments: [false, true]) func aParityConflictIsStillFound(besideAContinuousColumn: Bool) throws {
        let free = [Double](repeating: -Self.inf, count: 3)
        let lp = Self.model(
            [[1, -2, 0, 0, 0], [1, 0, -2, 0, 0], [0, 0, 0, 3, 7]], rl: [0, 1, -Self.inf], ru: [0, 1, 20],
            c: [0, 1, 0, -1, -1], xl: free + [0, 0], xu: free.map { -$0 } + [Self.inf, Self.inf],
            integer: besideAContinuousColumn ? [0, 1, 2, 3] : [0, 1, 2, 3, 4])
        var workspace = PresolveWorkspace(lp, tolerances: .default, mode: .reduceMILP, options: .init(rules: .milp))
        guard case .infeasible(let first)? = workspace.runPasses(stop: { false }) else {
            Issue.record("the passes find a point")
            return
        }
        #expect(workspace.readsRoundedNumbers && workspace.isInWholeNumbers != besideAContinuousColumn)
        #expect(workspace.rowsAdmitNoPoint(stop: { false }) == false)
        let reason = Self.reason(Presolve.run(lp, mode: .reduceMILP, options: .init(rules: .milp)))
        #expect(reason == first, "\(String(describing: reason)) for \(first)")
    }

    // MARK: - What the check costs a healthy run

    /// Rule L1 in the check and in the second run: `stop` is asked there too, and a yes at any
    /// question gives no answer.
    @Test func theCheckedVerdictAsksStop() throws {
        let lp = try #require((0..<400 as Range<UInt64>).lazy.map { Self.planted($0, decades: 6) }.first { lp in
            var workspace = PresolveWorkspace(lp, tolerances: .default, mode: .reduceMILP, options: .init(rules: .milp))
            if case .infeasible? = workspace.runPasses(stop: { false }) { return true }
            return false
        })
        var asked = 0
        _ = Presolve.run(lp, mode: .reduceMILP, options: .init(rules: .milp), stop: { asked += 1; return false })
        var passes = 0
        var workspace = PresolveWorkspace(lp, tolerances: .default, mode: .reduceMILP, options: .init(rules: .milp))
        _ = workspace.runPasses(stop: { passes += 1; return false })
        #expect(asked >= passes + 3, "\(asked) questions, \(passes) of them in the passes of the first run")
        for last in 1...asked {
            var count = 0
            let result = Presolve.run(lp, mode: .reduceMILP, options: .init(rules: .milp), stop: { count += 1; return count == last })
            #expect(result == nil, "stopped at question \(last) of \(asked)")
        }
    }

    /// The healthy twin: whole numbers, short binary fractions, and decimal numbers that leave
    /// less than 1e-9 of the column open give the end they gave, bit for bit, and the equation
    /// still fixes its column.
    @Test func aSideThatIsKnownWellFixesItsColumnAsBefore() {
        var g = SeededGenerator(seed: 0x5EED)
        for k in 0..<2_000 {
            // `a·x_0 + a_1·x_1 + a_2·x_2 = b` with x_1 and x_2 fixed.
            let unit = [1.0, 0.25, 0.01][k % 3]
            func number(_ size: Int) -> Double { Double(g.integer(in: -size...size)) * unit }
            let a = Double(g.integer(in: 1...50)) * unit
            let (a1, a2, v1, v2) = (number(500), number(500), number(300), number(300))
            let b = number(100_000)
            guard a1 != 0, a2 != 0 else { continue }
            let lp = Self.model([[a, a1, a2]], rl: [b], ru: [b], c: [1, 0, 0], xl: [-1e9, v1, v2], xu: [1e9, v1, v2])
            var workspace = PresolveWorkspace(lp, tolerances: .default, mode: .full)
            #expect(workspace.fixedColumns() == nil)
            let open = workspace.cancellationRounding(row: 0, side: .lower)
            if unit != 0.01 { #expect(open == 0, "\(a) \(a1) \(a2) \(v1) \(v2) \(b)") }
            #expect(open <= 1e-9 * a, "\(open) over \(a)")
            let ends = workspace.singletonBounds(row: 0, coefficient: a)
            #expect(ends.lower == workspace.rl[0] / a && ends.upper == ends.lower, "\(ends)")
            #expect(workspace.singletonRows() == nil && workspace.xl[0] == workspace.xu[0])
            // What the run says of the problem then rests on the model's own numbers.
            if unit != 0.01 { #expect(!workspace.readsRoundedNumbers) }
        }
    }

    /// The measure is no less than the error: a decimal number less another, each rounded to
    /// a double, is within `cancellationRounding` of the true difference, a whole number of
    /// hundred thousandths.
    @Test func whatACancellationLeavesOpenCoversItsError() {
        var g = SeededGenerator(seed: 0xD1FF)
        var open = 0, takenForExact = 0
        for _ in 0..<20_000 {
            let size = Int(pow(10, g.uniform(in: 1...14)))
            let large = g.integer(in: 1...size), small = g.integer(in: 0...Swift.min(size, 1_000_000))
            let (x, y) = (Double(large) / 1e5, Double(large - small) / 1e5)
            let difference = x - y
            let known = PresolveWorkspace.cancellationRounding(of: difference, terms: Swift.max(x, abs(y)))
            let isCovered = abs(difference - Double(small) / 1e5) <= known + 0.5 * difference.ulp
            if known > 0 {
                open += 1
                #expect(isCovered, "\(x) − \(y)")
            } else if !isCovered {
                takenForExact += 1
            }
        }
        // By chance a rounded difference is a whole multiple of 2¹³ units: one in 8192.
        #expect(open >= 15_000 && takenForExact <= 20, "\(open) open, \(takenForExact) taken for exact")
        #expect(PresolveWorkspace.cancellationRounding(of: 159518.00002 - 159518, terms: 159518) == 4 * 159518.0.ulp)
        #expect(PresolveWorkspace.cancellationRounding(of: 3, terms: 0) == 0)
        #expect(PresolveWorkspace.cancellationRounding(of: .infinity, terms: 5) == 0)
    }
}
