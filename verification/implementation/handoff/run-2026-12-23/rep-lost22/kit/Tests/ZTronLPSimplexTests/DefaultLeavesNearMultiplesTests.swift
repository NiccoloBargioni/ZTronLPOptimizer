// The default of `Presolve.Options.nearDuplicateColumns` since 2026-12-25, `.left` (specification
// v0.2 §13.17 item 106): rule P8 takes a rounded multiple and leaves a near multiple of a column to
// the engine. The two high findings of the closing review of group PRE-15 are in what the reading
// `.acceptedInsideRange`, the default until then, does with a near multiple. This file holds the
// seeded family that told the readings apart, as a test that stays: red with the old default,
// green with the new one, and red again if the default is turned back; and what the new default
// does not merge on healthy input, as a note. The interior point has the family's test too
// (`DefaultLeavesNearMultiplesInteriorPointTests`), and the switch its own (`PRE15SwitchTests`,
// core target).

import Testing
import ZTronLPNumerics
import ZTronLPTestSupport
@testable import ZTronLPCore
@testable import ZTronLPSimplex

/// The family of near multiples of the first repair pass of the closing review of group PRE-15
/// (its family A, 2026-12-24; the recipe is copied into the interior point's tests).
enum SeededNearMultiples {
    /// Problem `seed`: one column, column 0, and 2 to 12 near multiples of it with ratios of both
    /// signs (1, 2, 0.5, −1, −3), in 2 to 5 rows. Every entry of a near multiple but its first is
    /// 2e-11 to 9e-11 of itself away from the multiple, so that no pair is a rounded multiple and
    /// every pair is one of the detection (1e-10). The ranges of the near multiples go from 10 to
    /// 2000, and four in ten of them cost exactly the ratio times the cost of column 0, so that
    /// both halves of the rule are asked (the merge and the domination). Every row is an equation
    /// whose side is the row at `point`, a point inside every box: the problem has a point.
    static func problem(_ seed: UInt64) -> (lp: CompiledLP, point: [Double]) {
        var rng = SeededGenerator(seed: 15_100 + seed)
        let m = rng.integer(in: 2...5)
        let count = rng.integer(in: 2...12)
        let twin = (0..<m).map { _ in rng.uniform(in: 0.25...4) * (rng.chance(0.5) ? 1 : -1) }
        var rows = twin.map { [$0] }
        var c = [1.0]
        var xl = [0.0]
        var xu = [Double.infinity]
        var x = [rng.uniform(in: 0...50)]
        for _ in 0..<count {
            let ratio = [1, 2, 0.5, -1, -3][rng.integer(in: 0...4)]
            for i in 0..<m {
                let off = i == 0 ? 0 : rng.uniform(in: 2e-11...9e-11) * (rng.chance(0.5) ? 1 : -1)
                rows[i].append(ratio * twin[i] * (1 + off))
            }
            let range = 10 * [1, 3, 10, 30, 100, 200][rng.integer(in: 0...5)]
            let isMerged = rng.chance(0.4)
            c.append(isMerged ? ratio : ratio + (ratio > 0 ? 1 : -1))
            xl.append(isMerged && rng.chance(0.5) ? -Double(range) : 0)
            xu.append(Double(range))
            x.append(rng.uniform(in: 0...1) * Double(range))
        }
        let sides = rows.map { row in zip(row, x).reduce(0) { $0 + $1.0 * $1.1 } }
        var entries: [(row: Int, col: Int, value: Double)] = []
        for (i, row) in rows.enumerated() { for (j, value) in row.enumerated() where value != 0 { entries.append((i, j, value)) } }
        let lp = CompiledLP(
            a: SparseCSC.fromTriplets(rows: rows.count, cols: c.count, entries), c: c, xl: xl, xu: xu, rl: sides, ru: sides)
        return (lp, x)
    }

    /// The status without what it carries: a numerical failure has a text that counts its pivots.
    static func word(_ status: SolveStatus) -> String {
        String("\(status)".prefix { $0 != "(" })
    }

    /// What two answers of one problem are apart by: `nil` where they have the same word and,
    /// both optimal, objectives within `tolerance` of the larger of 1 and the second one's.
    static func apart<A: SolutionAnalysis>(_ a: A, _ b: A, tolerance: Double) -> String? {
        let first = word(a.status), second = word(b.status)
        guard first == second else { return "\(first) against \(second)" }
        guard first == "optimal", let x = a.objectiveValue, let y = b.objectiveValue else { return nil }
        return Swift.abs(x - y) <= tolerance * Swift.max(1, Swift.abs(y)) ? nil : "\(x) against \(y)"
    }

    /// How far `value` is above the objective of the point the problem was written from, in
    /// units of the larger of 1 and that objective's size; negative below it. That point holds
    /// its rows to the rounding of their sums and no better, and at duals of 1e10, which the
    /// nearly parallel columns of this family give, that rounding is worth a few millionths of
    /// the objective: an excess of that size says nothing (the test below has the numbers).
    static func excess(_ value: Double, _ lp: CompiledLP, _ point: [Double]) -> Double {
        let planted = lp.objective(at: point)
        return (value - planted) / Swift.max(1, Swift.abs(planted))
    }
}

@Suite struct DefaultLeavesNearMultiplesTests {
    /// The 400 problems of the family through the simplex, three ways: by the default, behind
    /// the reading `.acceptedInsideRange`, and without presolve.
    ///
    /// **By the default** rule P8 takes no pair of any of them, and each answer is the one
    /// without presolve: the same word and, where that is "optimal", the same objective (to the
    /// digit when this was measured; the test allows 1e-9 of it, and three problems, because the
    /// dense solve of the system library is not the same to the last bit in every process,
    /// §13.17 item 77 (i)). What the default costs is in the same numbers: the engine gets the
    /// nearly parallel columns. It ends 10 of these problems in a numerical failure with the dual
    /// method and 11 with the primal one, as it does without presolve, and behind the other reading
    /// 11 and 10: 4 problems that are answered "optimal" behind the other reading are not by the
    /// default, and 5 the other way (5 and 4 with the primal method).
    ///
    /// That is since the engine goes on from a claim of "infeasible" that nothing proves
    /// (`Simplex.pastTheCertificate`, 2026-12-25). Before, those claims were failures: 75 by the
    /// default against 53 behind the other reading with the dual method, 72 against 55 with the
    /// primal one, with 36 answered behind the other reading alone and 14 by the default alone
    /// (31 and 14).
    ///
    /// **Behind `.acceptedInsideRange`**, the default until 2026-12-25, the rule fires 1,786
    /// times on 378 of the problems, and the answer is another one than without presolve on 212
    /// of them with the dual method and on 213 with the primal one (224 and 222 before that step):
    /// another word, or an objective that is off by more than a millionth; on 169 and 172 the two
    /// are optima that are more than a hundredth apart (151 and 153 before it: fewer were answered
    /// both ways). And 19 objectives are called optimal that are above the
    /// objective of the point the problem was written from by 0.16 % to 74 % of it. Those are
    /// the two findings of the review (several near multiples fixed into one column, and a
    /// column fixed or merged through the range test whose reduced cost has the wrong sign) as a
    /// caller meets them. By the default and without presolve no objective is above that of the
    /// point by more than 4.1e-6 of it. Four are by more than a millionth. On seeds 15, 38 and
    /// 362 the excess is in exact arithmetic, to six digits, the duals
    /// of the answer (1.2e10 to 2.0e10) times what the two points miss the rows by (1e-15 to
    /// 1.5e-13, the rounding of the sums that the sides were written from): no finding, and the
    /// reason for the allowance of 1e-5 below (`handoff/run-2026-12-23/pre15L/above-planted.txt`).
    /// Seed 389 is answered since the engine goes on from a claim that nothing proves; its
    /// objective is the optimum of exact arithmetic to 1.3e-16.
    /// The numbers of the reading `.acceptedInsideRange` are pinned as what it costs; a repair
    /// of the reading moves them. All the counts of answers allow 3 either way, for the reason
    /// above.
    ///
    /// Since 2026-12-28 a presolved problem whose solve ends without an answer is solved without
    /// presolve (`Simplex.orWithoutPresolve`). By the default that changes nothing here, where the solve
    /// without presolve fails on the same problems. Behind `.acceptedInsideRange` 6 problems of each method
    /// are left without an answer where 11 and 10 were, none is answered by the default alone where 5 and 4
    /// were, and the answer is another one than without presolve on 207 and 209 where it was on 212 and 213.
    @Test(arguments: [Simplex.Method.dual, .primal])
    func onTheSeededNearMultiplesTheDefaultAnswersAsWithoutPresolve(_ method: Simplex.Method) async throws {
        var apartByDefault: [String] = []
        var apartInsideRange = 0, farInsideRange = 0
        var failures = [0, 0, 0]
        // Optimal above the planted point by more than a millionth and by more than a thousandth
        // of it, and the largest excess, for each of the three ways.
        var above = [0, 0, 0], wellAbove = [0, 0, 0]
        var largest = [0.0, 0.0, 0.0]
        // Optimal behind the reading and not by the default, how many of those above the planted
        // point, and the other way round.
        var onlyInsideRange = 0, onlyInsideRangeAbove = 0, onlyByDefault = 0
        var fired = 0, firedInsideRange = 0, modelsInsideRange = 0
        var insideRange = Simplex(method)
        insideRange.presolveOptions.nearDuplicateColumns = .acceptedInsideRange
        for seed in UInt64(0)..<400 {
            let (lp, point) = SeededNearMultiples.problem(seed)
            // The problem has a point: the one its sides were written from.
            let miss = lp.maxViolation(at: point)
            #expect(miss.bounds == 0 && miss.rows <= 1e-9, "seed \(seed): the planted point misses by \(miss)")
            fired += Presolve.run(lp).statistics.fired(.duplicateColumns)
            let taken = Presolve.run(lp, options: Presolve.Options(nearDuplicateColumns: .acceptedInsideRange))
                .statistics.fired(.duplicateColumns)
            firedInsideRange += taken
            if taken > 0 { modelsInsideRange += 1 }
            let answers = [
                try await Simplex(method).solve(lp, context: SolveContext()),
                try await insideRange.solve(lp, context: SolveContext()),
                try await Simplex(method, presolve: false).solve(lp, context: SolveContext()),
            ]
            for (way, answer) in answers.enumerated() {
                if SeededNearMultiples.word(answer.status) != "optimal" { failures[way] += 1 }
                guard answer.status == .optimal, let value = answer.objectiveValue else { continue }
                let excess = SeededNearMultiples.excess(value, lp, point)
                if excess > 1e-6 { above[way] += 1 }
                if excess > 1e-3 { wellAbove[way] += 1 }
                largest[way] = Swift.max(largest[way], excess)
            }
            if answers[1].status == .optimal, answers[0].status != .optimal {
                onlyInsideRange += 1
                if let value = answers[1].objectiveValue, SeededNearMultiples.excess(value, lp, point) > 1e-6 {
                    onlyInsideRangeAbove += 1
                }
            }
            if answers[0].status == .optimal, answers[1].status != .optimal { onlyByDefault += 1 }
            if let how = SeededNearMultiples.apart(answers[0], answers[2], tolerance: 1e-9) { apartByDefault.append("\(seed): \(how)") }
            if SeededNearMultiples.apart(answers[1], answers[2], tolerance: 1e-6) != nil { apartInsideRange += 1 }
            if answers[1].status == .optimal, answers[2].status == .optimal,
                SeededNearMultiples.apart(answers[1], answers[2], tolerance: 1e-2) != nil
            {
                farInsideRange += 1
            }
        }
        print("NEARDEFAULT \(method): by the default, inside range, without presolve: not optimal \(failures), optimal above the "
            + "planted point \(above), by more than a thousandth \(wellAbove), largest \(largest); P8 fired \(fired) by the default and \(firedInsideRange) inside range on \(modelsInsideRange) problems; "
            + "apart from the answer without presolve: by the default \(apartByDefault.count) \(apartByDefault.prefix(5)), inside range "
            + "\(apartInsideRange), of them optima more than a hundredth apart \(farInsideRange); optimal inside range and not by the "
            + "default \(onlyInsideRange) (\(onlyInsideRangeAbove) of them above the planted point), the other way \(onlyByDefault)")
        func near(_ a: Int, _ b: Int) -> Bool { Swift.abs(a - b) <= 3 }
        // (75, 53, 224, 151, 36) and (72, 55, 222, 153, 31) before the engine went on from a claim that nothing
        // proves, with 3 where 4 is asked below and 14 where 5 is.
        // (10, 11, 212, 169, 4) and (11, 10, 213, 172, 5), with 5 where 0 is asked below, before a presolved
        // problem without an answer was solved without presolve.
        let measured: (failures: Int, failuresInsideRange: Int, apart: Int, far: Int, lost: Int) =
            method == .dual ? (10, 6, 207, 169, 4) : (11, 6, 209, 172, 5)
        // The default: nothing of the rule's on this family, and the answers of the engine alone.
        #expect(fired == 0, "\(fired)")
        #expect(apartByDefault.count <= 3, "\(apartByDefault.count) of 400: \(apartByDefault.prefix(8))")
        #expect(near(failures[0], failures[2]) && near(failures[2], measured.failures), "\(failures)")
        #expect(near(above[0], above[2]) && near(above[2], 4), "\(above)")
        #expect(wellAbove[0] == 0 && wellAbove[2] == 0 && largest[0] <= 1e-5 && largest[2] <= 1e-5, "\(wellAbove), \(largest)")
        // What the default costs on it: the answers that the other reading has and it has not.
        #expect(near(onlyInsideRange, measured.lost) && near(onlyByDefault, 0), "\(onlyInsideRange), \(onlyByDefault)")
        // What the reading `.acceptedInsideRange` costs on it.
        #expect(firedInsideRange == 1786 && modelsInsideRange == 378, "\(firedInsideRange) on \(modelsInsideRange)")
        #expect(near(failures[1], measured.failuresInsideRange), "\(failures)")
        #expect(near(above[1], 19) && near(wellAbove[1], 19) && largest[1] > 0.5, "\(above), \(wellAbove), \(largest)")
        #expect(near(apartInsideRange, measured.apart) && near(farInsideRange, measured.far), "\(apartInsideRange), \(farInsideRange)")
    }

    /// What the default no longer merges on healthy input: the 1,995 wide planted problems
    /// (`ReviewDEF01Group.healthy`; rows and columns over 4, 6 and 8 decades, the copies of
    /// columns exact). In its passes the presolve merges 4,327 pairs behind
    /// `.acceptedInsideRange` and 4,108 by the default (`Presolve.run` hands on one fewer of
    /// each among its steps). Of the 219 that are not made, 208 are refused by the test of the
    /// costs alone: at the end of the run both columns are there, they pass the test of the
    /// columns and that of the merged bounds, and their working costs, which earlier steps of
    /// the run have moved, are no longer a rounded product (five units of 2⁻⁵³ apart where four
    /// are allowed, and the like). Of those, 58 are of columns that are multiples as written,
    /// with costs that are a rounded product as written, and 150 of columns that became rounded
    /// multiples when rows left (149 are no multiples over the rows as written, one is a near
    /// multiple). Of the other 11, a column of the pair has left by the end on 10.
    ///
    /// Those 208 are merges of healthy pairs, and what is lost with them is a reduction: the
    /// planted optima stay (`WithinTheCheckTests.theWidePlantedModelsKeepTheirOptima`,
    /// `ForcingRowSlackSolveTests`). A reading that left a near multiple of a column and judged
    /// the costs by the rounding that the run has accounted for would make them; it is offered
    /// in §13.17 item 106 and not built.
    @Test func whatTheDefaultDoesNotMergeOnTheWidePlantedProblems() {
        func passes(_ lp: CompiledLP, _ reading: Presolve.Options.NearDuplicateColumns?) -> PresolveWorkspace {
            var options = Presolve.Options()
            if let reading { options.nearDuplicateColumns = reading }
            var workspace = PresolveWorkspace(lp, tolerances: .default, mode: .full, options: options)
            _ = workspace.runPasses(stop: { false })
            return workspace
        }
        func merges(_ workspace: PresolveWorkspace) -> [(kept: Int, removed: Int, ratio: Double)] {
            workspace.steps.compactMap { step -> (kept: Int, removed: Int, ratio: Double)? in
                if case .mergedColumn(let kept, let removed, let ratio, _, _, _, _) = step { return (kept, removed, ratio) }
                return nil
            }
        }
        var insideRange = 0, byDefault = 0, notMade = 0
        var byTheCosts = 0, asWritten = 0, afterRowsLeft = 0, noMultiplesAsWritten = 0, gone = 0
        for k in 0..<3334 where (k / 5) % 5 >= 2 {
            let lp = ReviewDEF01Group.healthy(k).lp
            let inside = passes(lp, .acceptedInsideRange)
            let left = passes(lp, nil)
            let made = Set(merges(left).map { "\($0.kept) \($0.removed) \($0.ratio.bitPattern)" })
            insideRange += merges(inside).count
            byDefault += merges(left).count
            let fresh = PresolveWorkspace(lp, tolerances: .default, mode: .full, options: Presolve.Options())
            for pair in merges(inside) where !made.contains("\(pair.kept) \(pair.removed) \(pair.ratio.bitPattern)") {
                notMade += 1
                guard left.columnActive[pair.kept], left.columnActive[pair.removed] else {
                    gone += 1
                    continue
                }
                let moved = left.c[pair.kept] != fresh.c[pair.kept] || left.c[pair.removed] != fresh.c[pair.removed]
                guard left.mergeCostsTest(kept: pair.kept, removed: pair.removed, ratio: pair.ratio) == nil,
                    left.mergeColumnsTest(kept: pair.kept, removed: pair.removed, ratio: pair.ratio) != nil,
                    left.mergedBounds(pair.kept, pair.removed, ratio: pair.ratio) != nil, moved
                else { continue }
                byTheCosts += 1
                // The two columns over every row of the problem as written, and their costs as written.
                let written = fresh.dominationResiduals(kept: pair.kept, removed: pair.removed, ratio: pair.ratio)
                if written?.rounded != true {
                    afterRowsLeft += 1
                    if written == nil { noMultiplesAsWritten += 1 }
                } else if fresh.mergeCostsTest(kept: pair.kept, removed: pair.removed, ratio: pair.ratio) != nil {
                    asWritten += 1
                }
            }
        }
        print("NEARDEFAULT the wide planted problems: \(insideRange) merges inside range, \(byDefault) by the default, \(notMade) not made: "
            + "\(byTheCosts) by the test of the costs alone (\(asWritten) of multiples as written, \(afterRowsLeft) of columns that "
            + "became multiples, \(noMultiplesAsWritten) of them no multiples as written), \(gone) with a column gone")
        #expect(insideRange == 4327 && byDefault == 4108 && notMade == 219, "\(insideRange), \(byDefault), \(notMade)")
        #expect(
            byTheCosts == 208 && asWritten == 58 && afterRowsLeft == 150 && noMultiplesAsWritten == 149,
            "\(byTheCosts), \(asWritten), \(afterRowsLeft), \(noMultiplesAsWritten)")
        #expect(asWritten + afterRowsLeft == byTheCosts && gone == 10, "\(gone)")
    }
}
