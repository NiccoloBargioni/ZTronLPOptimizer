// Dropping the slack cuts after the last round (CUT-13): `CutLoop.bindingCuts`,
// `CutLoop.droppingSlackCuts` and the end of `CutLoop.runCutLoop`. The mathematics is in
// `verification/lean/DroppedCuts.lean` (D1 to D9).

import Foundation
import Testing
import ZTronLPCore
import ZTronLPNumerics
import ZTronLPSimplex
import ZTronLPTestSupport
@testable import ZTronLPBranchAndBound

private let inf = Double.infinity

extension CutTests {
    /// max 2x + y, 2x + 2y ≤ 7, x and y integers in [0, 10]. The LP ends at (3.5, 0).
    func droppingModel() -> CompiledLP {
        denseMIP(c: [2, 1], rows: [[2, 2]], rl: [-inf], ru: [7], xu: [10, 10], integer: [0, 1], sense: .maximize)
    }

    /// x ≤ 3 on `droppingModel`: it moves the optimum to (3, 0.5), where it holds with equality
    /// and has a multiplier that is not 0, so no optimal basis has its logical basic.
    var droppingBindingCut: Cut { Cut(columns: [0], coefficients: [1], atMost: 3, family: .gomory) }

    /// x + y ≤ 9 on `droppingModel`: the model's row keeps x + y at 3.5 or less, so no point
    /// reaches it and its logical is basic in every basis that has a point.
    var droppingSlackCut: Cut { Cut(columns: [0, 1], coefficients: [1, 1], atMost: 9, family: .knapsackCover) }

    /// What a loop of one round hands back when it chooses `cuts` on `lp`: the LP with the
    /// rows, solved again from the root's basis. Made of the loop's parts, so that it is the
    /// result before any cut is dropped whatever `runCutLoop` ends with.
    func droppingResult(of lp: CompiledLP, cuts: [Cut]) async throws -> CutLoopResult {
        let solved = try await roundsRoot(lp)
        let outcome = try await loopResolve(solved, with: cuts)
        guard case .optimal = outcome.status else {
            throw DroppingTestError.notOptimal("\(outcome.status)")
        }
        return CutLoopResult(
            lp: CutLoop.augmented(lp, with: cuts, firstName: 1), x: outcome.x, basis: outcome.basis,
            bound: try #require(outcome.dualBound), cuts: cuts, summary: .empty, infeasible: false)
    }

    // MARK: CUT-13.1: which cuts are binding

    /// Row CUT-13.1. A result with one binding and one slack cut, in both orders: only the row
    /// of the binding one is returned, as its index among the rows of the result's LP.
    @Test func slackCutsAreIdentified() async throws {
        let lp = droppingModel()
        let (binding, slack) = (droppingBindingCut, droppingSlackCut)
        let cases: [(cuts: [Cut], expected: [Int])] = [
            ([binding, slack], [1]), ([slack, binding], [2]), ([binding], [1]), ([slack], []), ([], []),
            ([slack, binding, slack], [2]),
        ]
        for (k, (cuts, expected)) in cases.enumerated() {
            let result = try await droppingResult(of: lp, cuts: cuts)
            #expect(CutLoop.bindingCuts(of: result, originalRows: lp.m) == expected, "case \(k)")
            // The example is what its comments say: the binding cut holds with equality and the
            // slack one is far from its bound.
            if cuts.contains(where: { $0.columns == binding.columns }) {
                #expect(abs(result.x[0] - 3) <= 1e-9 && abs(result.x[1] - 0.5) <= 1e-9, "case \(k): \(result.x)")
            } else {
                #expect(abs(result.x[0] - 3.5) <= 1e-9 && abs(result.x[1]) <= 1e-9, "case \(k): \(result.x)")
            }
        }
    }

    /// The rows before `originalRows` are the problem's and are never returned, binding or not:
    /// the row of `droppingModel` holds with equality at the optimum and its logical is not
    /// basic. Counted from row 0 it would be listed.
    @Test func theRowsOfTheProblemAreNotCuts() async throws {
        let lp = droppingModel()
        let result = try await droppingResult(of: lp, cuts: [droppingBindingCut, droppingSlackCut])
        #expect(result.basis.status[lp.n] != .basic, "another model is needed for this test")
        #expect(CutLoop.bindingCuts(of: result, originalRows: 1) == [1])
        #expect(CutLoop.bindingCuts(of: result, originalRows: 0) == [0, 1])
        #expect(CutLoop.bindingCuts(of: result, originalRows: 2).isEmpty)
        #expect(CutLoop.bindingCuts(of: result, originalRows: 3).isEmpty)
    }

    /// "Binding" is read from the basis alone: every status but `.basic` counts, and the point
    /// is not looked at.
    @Test func aCutIsBindingByItsStatusAlone() async throws {
        let lp = droppingModel()
        var result = try await droppingResult(of: lp, cuts: [droppingSlackCut, droppingSlackCut])
        #expect(CutLoop.bindingCuts(of: result, originalRows: 1).isEmpty)
        for status in [BasisStatus.atLower, .atUpper, .fixed, .free] {
            result.basis.status[lp.n + 2] = status
            #expect(CutLoop.bindingCuts(of: result, originalRows: 1) == [2], "\(status)")
        }
        result.basis.status[lp.n + 1] = .atLower
        #expect(CutLoop.bindingCuts(of: result, originalRows: 1) == [1, 2])
    }

    /// A basis that is not of the result's LP, or more rows of the problem than the LP has,
    /// stops the process, as the doc says.
    @Test func bindingCutsStopsOnABasisOfAnotherProblem() async {
        await #expect(processExitsWith: .failure) {
            let tests = CutTests()
            var result = try await tests.droppingResult(of: tests.droppingModel(), cuts: [tests.droppingSlackCut])
            result.basis.status.removeLast()
            _ = CutLoop.bindingCuts(of: result, originalRows: 1)
        }
        await #expect(processExitsWith: .failure) {
            let tests = CutTests()
            let result = try await tests.droppingResult(of: tests.droppingModel(), cuts: [tests.droppingSlackCut])
            _ = CutLoop.bindingCuts(of: result, originalRows: 3)
        }
    }
}

enum DroppingTestError: Error {
    case notOptimal(String)
}

// MARK: - CUT-13.2: the LP and the basis without the slack cuts

extension CutTests {
    /// 12 relaxations over integers in [0, 3] and 12 over binaries, where there are covers too.
    func droppingRelaxations(seed: UInt64) async throws -> [SolvedLP] {
        var solved = try await solvedRelaxations(12, seed: seed)
        for k in 0..<12 {
            solved.append(
                try await roundsRoot(
                    InstanceGenerator.randomMILP(rows: 4 + k % 3, columns: 10 + k % 4, seed: seed &+ 100 &+ UInt64(k))))
        }
        return solved
    }

    /// Results of the loop with every cut of its rounds still a row: what `droppingSlackCuts` is
    /// given. Of `droppingRelaxations`, the ones that went through a round and have a point.
    func droppingLoopResults(seed: UInt64) async throws -> [(solved: SolvedLP, result: CutLoopResult)] {
        var results: [(solved: SolvedLP, result: CutLoopResult)] = []
        for one in try await droppingRelaxations(seed: seed) {
            let result = try await roundsRun(one)
            if result.summary.rounds > 0 && !result.infeasible { results.append((one, result)) }
        }
        return results
    }

    /// The entries of row `i` of `lp`, by column.
    private func droppingRow(_ i: Int, of lp: CompiledLP) -> (columns: [Int32], values: [Double]) {
        let range = lp.aT.range(ofColumn: i)
        return (Array(lp.aT.rowIndex[range]), Array(lp.aT.values[range]))
    }

    /// Row CUT-13.2. After the dropping every cut row has a nonbasic logical, and the basis has
    /// one basic entry for each row: m + the cuts kept. Over the results some cuts go and some
    /// stay.
    @Test func onlyBindingCutsRemain() async throws {
        var (results, dropped, kept) = (0, 0, 0)
        for (k, (solved, result)) in try await droppingLoopResults(seed: 0x13_02).enumerated() {
            let (m, n) = (solved.lp.m, solved.lp.n)
            let reduced = CutLoop.droppingSlackCuts(result, original: solved.lp)
            let left = reduced.lp.m - m
            #expect(left >= 0 && left == reduced.cuts.count, "model \(k)")
            guard reduced.basis.status.count == n + m + left else {
                Issue.record("model \(k): \(reduced.basis.status.count) statuses for \(n) + \(m) + \(left) columns")
                continue
            }
            for i in m..<(m + left) {
                #expect(reduced.basis.status[n + i] != .basic, "model \(k): the logical of cut row \(i) is basic")
            }
            #expect(reduced.basis.status.filter { $0 == .basic }.count == m + left, "model \(k)")
            #expect(reduced.basis.basic.count == m + left, "model \(k)")
            results += 1
            dropped += result.cuts.count - left
            kept += left
        }
        #expect(results >= 12 && dropped >= 12 && kept >= 12, "\(results) results, \(dropped) cuts dropped, \(kept) kept")
    }

    /// What comes back is the problem with the binding cuts under its rows, in their order, as
    /// `augmented` makes it (so the rows are named on from `cut1`), and the basis of the result
    /// without the entries of the cuts that went: the statuses of the problem's columns and rows
    /// as they were, then those of the kept logicals, and the basic columns in the order they
    /// had. Point, bound and summary are untouched.
    @Test func theReducedResultIsTheProblemWithTheBindingCuts() async throws {
        for (k, (solved, result)) in try await droppingLoopResults(seed: 0x13_02).enumerated() {
            let (m, n) = (solved.lp.m, solved.lp.n)
            let binding = CutLoop.bindingCuts(of: result, originalRows: m)
            let cuts = binding.map { result.cuts[$0 - m] }
            let reduced = CutLoop.droppingSlackCuts(result, original: solved.lp)
            let expected = CutLoop.augmented(solved.lp, with: cuts, firstName: 1)
            #expect(roundsSame(reduced.cuts, cuts), "model \(k)")
            #expect(reduced.lp.a == expected.a && reduced.lp.rl == expected.rl && reduced.lp.ru == expected.ru, "model \(k)")
            #expect(reduced.lp.names.rows == expected.names.rows, "model \(k)")
            #expect(
                Array(reduced.lp.names.rows.suffix(cuts.count)) == (0..<cuts.count).map { "cut\($0 + 1)" }, "model \(k)")
            #expect(reduced.lp.c == solved.lp.c && reduced.lp.xl == solved.lp.xl && reduced.lp.xu == solved.lp.xu, "model \(k)")
            #expect(reduced.lp.integerColumns == solved.lp.integerColumns && reduced.lp.sense == solved.lp.sense, "model \(k)")
            // Each kept row is the row it was, entry for entry.
            for (p, i) in binding.enumerated() where m + p < reduced.lp.m {
                let (was, now) = (droppingRow(i, of: result.lp), droppingRow(m + p, of: reduced.lp))
                #expect(was.columns == now.columns && was.values == now.values, "model \(k), row \(i)")
                #expect(result.lp.rl[i] == reduced.lp.rl[m + p] && result.lp.ru[i] == reduced.lp.ru[m + p], "model \(k), row \(i)")
            }
            // The basis.
            #expect(
                reduced.basis.status == Array(result.basis.status[..<(n + m)]) + binding.map { result.basis.status[n + $0] },
                "model \(k)")
            #expect(reduced.basis.basic == result.basis.basic.filter { Int($0) < n + m }, "model \(k)")
            #expect(
                reduced.basis.basic.allSatisfy { Int($0) < reduced.basis.status.count && reduced.basis.status[Int($0)] == .basic },
                "model \(k)")
            #expect(Set(reduced.basis.basic).count == reduced.basis.basic.count, "model \(k)")
            // The rest.
            #expect(reduced.x == result.x && reduced.bound == result.bound && !reduced.infeasible, "model \(k)")
            #expect(reduced.summary == result.summary, "model \(k)")
            // Nothing more to drop: every cut left is binding, and a second pass changes nothing.
            #expect(CutLoop.bindingCuts(of: reduced, originalRows: m) == Array(m..<reduced.lp.m), "model \(k)")
            #expect(roundsSame(CutLoop.droppingSlackCuts(reduced, original: solved.lp), reduced), "model \(k)")
        }
    }

    /// The example of row CUT-13.1 with the binding cut between two slack ones: one cut row is
    /// left, the binding one, renamed `cut1`, and its logical keeps its status.
    @Test func theSlackCutsOfTheExampleGo() async throws {
        let lp = droppingModel()
        let result = try await droppingResult(of: lp, cuts: [droppingSlackCut, droppingBindingCut, droppingSlackCut])
        let reduced = CutLoop.droppingSlackCuts(result, original: lp)
        #expect(reduced.lp.m == 2 && reduced.lp.names.rows.last == "cut1" && reduced.lp.rl == [-inf, -3])
        #expect(roundsSame(reduced.cuts, [droppingBindingCut]))
        #expect(reduced.basis.status.count == 4 && reduced.basis.status[3] == result.basis.status[2 + 2])
        #expect(reduced.basis.status.filter { $0 == .basic }.count == 2 && reduced.x == result.x)
        // Slack cuts alone: the problem comes back, with the basis of its own columns and row.
        let slackOnly = try await droppingResult(of: lp, cuts: [droppingSlackCut, droppingSlackCut])
        let none = CutLoop.droppingSlackCuts(slackOnly, original: lp)
        #expect(none.lp.m == 1 && none.cuts.isEmpty && none.lp.a == lp.a && none.lp.names.rows == lp.names.rows)
        #expect(none.basis.status == Array(slackOnly.basis.status[..<3]) && none.basis.basic.count == 1)
    }

    /// Where every cut is binding, and where there is none, the result comes back as it is.
    @Test func aResultWithoutSlackCutsComesBackAsItIs() async throws {
        let lp = droppingModel()
        for cuts in [[droppingBindingCut], []] {
            let result = try await droppingResult(of: lp, cuts: cuts)
            let reduced = CutLoop.droppingSlackCuts(result, original: lp)
            #expect(roundsSame(reduced, result) && reduced.lp.m == lp.m + cuts.count)
        }
    }

    /// An LP without a point has no optimal basis, and the statuses of the basis its run ended
    /// on say nothing about which rows are needed (`D8` of `verification/lean/DroppedCuts.lean`):
    /// x ≥ 11 against x ≤ 10 with its logical basic is the row that leaves no point, and the
    /// rule of the statuses would drop it. An infeasible result comes back as it is.
    @Test func anInfeasibleResultKeepsEveryCut() async throws {
        let lp = droppingModel()
        let contradiction = Cut(columns: [0], coefficients: [1], atLeast: 11, family: .gomory)
        let augmented = CutLoop.augmented(lp, with: [contradiction], firstName: 1)
        let basis = Basis(status: [.atUpper, .atLower, .basic, .basic], basic: [2, 3])
        var result = CutLoopResult(
            lp: augmented, x: [10, 0], basis: basis, bound: -7, cuts: [contradiction], summary: .empty, infeasible: true)
        #expect(try await Simplex(.dual, presolve: false).solve(augmented).status == .infeasible)
        #expect(CutLoop.bindingCuts(of: result, originalRows: 1).isEmpty)
        let kept = CutLoop.droppingSlackCuts(result, original: lp)
        #expect(roundsSame(kept, result) && kept.lp.m == 2 && kept.infeasible)
        // The same result without the mark loses the row, and the LP that is left has a point.
        result.infeasible = false
        let dropped = CutLoop.droppingSlackCuts(result, original: lp)
        #expect(dropped.lp.m == 1 && dropped.cuts.isEmpty)
        #expect(try await Simplex(.dual, presolve: false).solve(dropped.lp).status == .optimal)
        // And from the loop itself (the model of `anInfeasibleCutLPIsReported`).
        let noInteger = denseMIP(c: [1, 2], rows: [[2, 2]], rl: [3], ru: [3.5], xu: [3, 3], integer: [0, 1])
        let looped = try await roundsRun(try await roundsRoot(noInteger))
        try #require(looped.infeasible && !looped.cuts.isEmpty)
        #expect(roundsSame(CutLoop.droppingSlackCuts(looped, original: noInteger), looped))
    }

    /// A problem that is not the one the result was made from stops the process, as the doc says:
    /// with another number of rows the cuts would be counted from the wrong row.
    @Test func droppingStopsOnAnotherProblem() async {
        await #expect(processExitsWith: .failure) {
            let tests = CutTests()
            let lp = tests.droppingModel()
            let result = try await tests.droppingResult(of: lp, cuts: [tests.droppingSlackCut])
            _ = CutLoop.droppingSlackCuts(result, original: result.lp)
        }
        await #expect(processExitsWith: .failure) {
            let tests = CutTests()
            let lp = tests.droppingModel()
            let result = try await tests.droppingResult(of: lp, cuts: [tests.droppingSlackCut])
            let wider = denseMIP(c: [2, 1, 0], rows: [[2, 2, 0]], rl: [-.infinity], ru: [7], xu: [10, 10, 10], integer: [0, 1])
            _ = CutLoop.droppingSlackCuts(result, original: wider)
        }
    }
}

// MARK: - CUT-13.4: the loop ends with the dropping

extension CutTests {
    /// The loop as the search calls it, with nothing asked for beyond its own parameters: it
    /// ends with the dropping. (`roundsRun` asks for every cut of the rounds.)
    func droppingRun(_ solved: SolvedLP, _ options: Cuts = .default) async throws -> CutLoopResult {
        var gate = WorkGate(deadline: .none)
        return try await CutLoop.runCutLoop(
            lp: solved.lp, x: solved.x, basis: solved.basis, objective: loopObjective(solved), options: options,
            tolerances: .default, context: SolveContext(), gate: &gate)
    }

    /// Row CUT-13.4. `kept` is the number of cut rows in the LP handed back, and at most the
    /// number applied. Over the models it is below it on some and equal on some.
    @Test func theSummaryCountsKeptCuts() async throws {
        var (withRounds, fewer, equal, keptInAll, appliedInAll) = (0, 0, 0, 0, 0)
        for (k, solved) in try await droppingRelaxations(seed: 0x13_02).enumerated() {
            let result = try await droppingRun(solved)
            let applied = result.summary.applied.values.reduce(0, +)
            let kept = result.summary.kept
            #expect(kept == result.lp.m - solved.lp.m, "model \(k)")
            #expect(kept <= applied && kept >= 0, "model \(k): \(kept) kept of \(applied)")
            #expect(kept == result.cuts.count, "model \(k)")
            guard result.summary.rounds > 0 else {
                #expect(kept == 0 && applied == 0, "model \(k)")
                continue
            }
            withRounds += 1
            if kept < applied { fewer += 1 } else { equal += 1 }
            keptInAll += kept
            appliedInAll += applied
        }
        #expect(withRounds >= 12 && fewer >= 6, "\(withRounds) with rounds, \(fewer) with a cut dropped, \(equal) without")
        #expect(keptInAll >= 12 && keptInAll < appliedInAll, "\(keptInAll) kept of \(appliedInAll)")
    }

    /// The loop's result is that of its rounds without the slack cuts: `droppingSlackCuts` of
    /// the result that has every cut, with `kept` counted. Every cut row left has a nonbasic
    /// logical; the other counts are those of the rounds.
    @Test func theLoopEndsWithTheDropping() async throws {
        var changed = 0
        for (k, solved) in try await droppingRelaxations(seed: 0x13_02).enumerated() {
            let m = solved.lp.m
            let rounds = try await roundsRun(solved)
            let result = try await droppingRun(solved)
            #expect(rounds.summary.kept == rounds.cuts.count && rounds.lp.m == m + rounds.cuts.count, "model \(k)")
            var expected = CutLoop.droppingSlackCuts(rounds, original: solved.lp)
            expected.summary.kept = expected.cuts.count
            #expect(roundsSame(result, expected), "model \(k)")
            #expect(result.basis.status.count == result.lp.n + result.lp.m, "model \(k)")
            if !result.infeasible && result.basis.status.count == result.lp.n + result.lp.m {
                #expect(CutLoop.bindingCuts(of: result, originalRows: m) == Array(m..<result.lp.m), "model \(k)")
            }
            var summary = result.summary
            summary.kept = rounds.summary.kept
            #expect(summary.withoutTime == rounds.summary.withoutTime, "model \(k)")
            if result.lp.m < rounds.lp.m { changed += 1 }
        }
        #expect(changed >= 6, "\(changed) models with a cut dropped")
    }

    /// Without a round nothing is kept and the summary is the empty one.
    @Test func noRoundKeepsNoCut() async throws {
        let solved = try await roundsRoot(roundsKnapsack())
        let result = try await droppingRun(solved, Cuts(maxRounds: 0))
        #expect(result.summary.kept == 0 && result.summary.withoutTime == .empty && result.lp.m == solved.lp.m)
        #expect(result.basis == solved.basis && result.x == solved.x)
    }

    /// The stalling example of row CUT-12.4: three rounds, each with the cut x ≤ x* − 4e-5. A
    /// later cut makes the earlier ones slack, so one of the three applied is kept, the last,
    /// and the LP handed back has the problem's row and that one.
    @Test func ofCutsThatReplaceEachOtherTheLastIsKept() async throws {
        let lp = denseMIP(c: [-1], rows: [[1]], rl: [-inf], ru: [2.5], xu: [10], integer: [0])
        let solved = try await roundsRoot(lp)
        var gate = WorkGate(deadline: .none)
        let result = try await CutLoop.runCutLoop(
            lp: lp, x: solved.x, basis: solved.basis, objective: loopObjective(solved), options: .default,
            tolerances: .default, context: SolveContext(),
            separator: { result in
                var cut = Cut(columns: [0], coefficients: [1], atMost: result.x[0] - 4e-5, family: .gomory)
                cut.setEfficacy(at: result.x)
                return ([cut], [])
            }, gate: &gate)
        #expect(result.summary.rounds == 3 && result.summary.applied == [.gomory: 3] && result.summary.kept == 1)
        #expect(result.lp.m == 2 && result.cuts.count == 1 && result.lp.names.rows.last == "cut1")
        #expect(result.cuts.first.map { abs($0.lower + (2.5 - 3 * 4e-5)) <= 1e-12 } == true)
        #expect(abs(result.x[0] - (2.5 - 3 * 4e-5)) <= 1e-9)
        #expect(result.basis.status.count == 3 && result.basis.status[2] != .basic)
    }

    /// A loop that ends infeasible keeps every cut: the LP handed back is the one without a
    /// point (`anInfeasibleResultKeepsEveryCut` says why).
    @Test func anInfeasibleLoopKeepsItsCuts() async throws {
        let lp = denseMIP(c: [1, 2], rows: [[2, 2]], rl: [3], ru: [3.5], xu: [3, 3], integer: [0, 1])
        let solved = try await roundsRoot(lp)
        let result = try await droppingRun(solved)
        let applied = result.summary.applied.values.reduce(0, +)
        #expect(result.infeasible && applied > 0 && result.summary.kept == applied && result.cuts.count == applied)
        #expect(result.lp.m == lp.m + applied)
        #expect(try await Simplex(.dual, presolve: false).solve(result.lp).status == .infeasible)
        #expect(roundsSame(result, try await roundsRun(solved)))
    }

    /// After a stop the rounds that finished are handed back, and their slack cuts are dropped
    /// like any others: a stop inside the third round leaves the result of a loop of two.
    @Test func aStoppedLoopDropsItsSlackCutsToo() async throws {
        var checked = 0
        for solved in try await droppingRelaxations(seed: 0x13_02) {
            let two = try await droppingRun(solved, Cuts(maxRounds: 2))
            guard try await roundsRun(solved).summary.rounds > 2, two.summary.kept < two.summary.applied.values.reduce(0, +)
            else { continue }
            let propagated = CutLoop.propagatedBounds(of: solved.lp, tolerances: .default)
            let flag = StopFlag()
            var gate = WorkGate(deadline: .none, checkEvery: 1)
            gate.stopFlag = flag
            let stopped = try await CutLoop.runCutLoop(
                lp: solved.lp, x: solved.x, basis: solved.basis, objective: loopObjective(solved), options: .default,
                tolerances: .default, context: SolveContext(),
                separator: { result in
                    if result.summary.rounds == 2 { flag.set() }
                    return CutLoop.separate(
                        lp: result.lp, x: result.x, basis: result.basis, propagated: propagated, options: .default,
                        tolerances: .default)
                }, gate: &gate)
            #expect(stopped.summary.rounds == 2 && roundsSame(stopped.cuts, two.cuts) && stopped.basis == two.basis)
            #expect(stopped.lp.a == two.lp.a && stopped.summary.kept == two.summary.kept && stopped.x == two.x)
            checked += 1
            if checked == 2 { break }
        }
        #expect(checked >= 1, "no model with more than two rounds and a slack cut after two")
    }

    /// The separator of a round is given every cut of the rounds before it, slack or not: the
    /// dropping comes after the last round, not between them. Each cut here makes the one before
    /// it slack, and the separator gives a cut only while the LP it is shown has a row for every
    /// round so far: a loop that dropped between the rounds would end after two.
    @Test func theRoundsSeeEveryCut() async throws {
        let lp = denseMIP(c: [-1], rows: [[1]], rl: [-inf], ru: [2.5], xu: [10], integer: [0])
        let solved = try await roundsRoot(lp)
        var gate = WorkGate(deadline: .none)
        let result = try await CutLoop.runCutLoop(
            lp: lp, x: solved.x, basis: solved.basis, objective: loopObjective(solved), options: .default,
            tolerances: .default, context: SolveContext(),
            separator: { result in
                let rounds = result.summary.rounds
                guard result.lp.m == 1 + rounds && result.cuts.count == rounds else { return ([], []) }
                var cut = Cut(columns: [0], coefficients: [1], atMost: result.x[0] - 4e-5, family: .gomory)
                cut.setEfficacy(at: result.x)
                return ([cut], [])
            }, gate: &gate)
        #expect(result.summary.rounds == 3 && result.summary.kept == 1, "\(result.summary)")
    }
}
