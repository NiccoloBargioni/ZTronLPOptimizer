// Review of group PRE-21, item 8 of the brief: the model "aggregation 11" of
// `MIRCutTests.mirCutsAreValidInTheLoop`, on which the search with `mir` gives up (item 48)
// since M1 joined the default rules. Are the bounds M1 leaves valid for every point of the
// model, by the mixed enumeration of the test's own oracle?
// Target: ZTronLPBranchAndBoundTests (it reads `MIRCutTests.aggregationModel`).

import Testing
@testable import ZTronLPBranchAndBound
import ZTronLPCore
import ZTronLPSimplex
import ZTronLPTestSupport

@Suite("PRE-21 review: aggregation 11 and the bounds of M1")
struct BoundTighteningAggregation11Tests {
    typealias Rules = Presolve.Options.Rules
    static let simplex = Simplex(.dual, presolve: false)

    /// Every assignment of the integer columns: the LP over the continuous columns of the model
    /// as given and of the model with the bounds of the default `.boundsOnly` presolve. No
    /// assignment the model admits is lost, and the optimum of each is the same within 1e-9.
    ///
    /// (Brought up to date in PRE-22.5, 2026-12-20: the presolve is the default one without
    /// `.dominatedColumns`. Since then P4 fixes through the bounds in this mode, M2 of §7.3,
    /// and a dominated column fixed so keeps the optimum and not every assignment:
    /// `fix_lower_drops_points` in `verification/lean/BoundRulesAsBounds.lean`. P2 and P3
    /// keep every point and stay in.)
    @Test func m1sBoundsKeepEveryPointOfAggregation11() async throws {
        let lp = MIRCutTests.aggregationModel(11)
        let pre = Presolve.run(
            lp, tolerances: Simplex(.primal).searchTolerances, mode: .boundsOnly,
            options: .init(rules: Rules.all.subtracting(.dominatedColumns)))
        #expect(pre.outcome == .reduced)
        print("AGG11 M1 fired \(pre.statistics.fired(.boundTightening)), bounds tightened \(pre.statistics.boundsTightened)")
        print("AGG11 bounds as given \(Array(zip(lp.xl, lp.xu)))")
        print("AGG11 bounds after    \(Array(zip(pre.reduced.xl, pre.reduced.xu)))")
        let integers = lp.integerColumns.map(Int.init)
        var digit = [Int](repeating: 0, count: integers.count)
        let lower = integers.map { Int(lp.xl[$0]) }
        let count = integers.map { Int(lp.xu[$0] - lp.xl[$0]) + 1 }
        var (feasible, lost, differ) = (0, 0, 0)
        while true {
            var xl = lp.xl, xu = lp.xu
            var rxl = pre.reduced.xl, rxu = pre.reduced.xu
            for (p, j) in integers.enumerated() {
                let v = Double(lower[p] + digit[p])
                (xl[j], xu[j]) = (v, v)
                // The reduced model's bounds of an integer column hold the value or the
                // assignment is cut off by them.
                if v < rxl[j] || v > rxu[j] { rxl[j] = 1; rxu[j] = 0 } else { (rxl[j], rxu[j]) = (v, v) }
            }
            let given = try await Self.simplex.solve(lp.relaxed().withColumnBounds(xl: xl, xu: xu))
            if given.status == .optimal {
                feasible += 1
                let reducedBoundsCross = zip(rxl, rxu).contains { $0 > $1 }
                if reducedBoundsCross {
                    lost += 1
                    Issue.record("assignment \(digit) is cut off by the integer bounds; objective as given \(given.objectiveValue ?? .nan)")
                } else {
                    let after = try await Self.simplex.solve(pre.reduced.relaxed().withColumnBounds(xl: rxl, xu: rxu))
                    if after.status != .optimal {
                        lost += 1
                        Issue.record("assignment \(digit): \(after.status) with M1's bounds, optimal as given")
                    } else if abs((after.objectiveValue ?? .nan) - (given.objectiveValue ?? .nan)) > 1e-9 {
                        differ += 1
                        Issue.record("assignment \(digit): \(after.objectiveValue ?? .nan) with M1's bounds, \(given.objectiveValue ?? .nan) as given")
                    }
                }
            }
            var p = integers.count - 1
            while p >= 0 && digit[p] == count[p] - 1 { digit[p] = 0; p -= 1 }
            if p < 0 { break }
            digit[p] += 1
        }
        print("AGG11 assignments feasible as given \(feasible), lost with M1's bounds \(lost), optimum moved \(differ)")
        #expect(lost == 0 && differ == 0)
        // The searches, for the record.
        let reference = try await IntegerEnumeration.mixedOptimum(of: lp, lp: { try await Self.simplex.solve($0) })
        for method in [Simplex.Method.primal, .dual] {
            for (label, rules) in [("default", Rules.all), ("without M1", Rules.all.subtracting(.boundTightening))] {
                let run = try await BranchAndBound(
                    engine: Simplex(method), cuts: Cuts(gomory: false, knapsackCover: false, mir: true), presolveRules: rules
                ).solve(lp)
                print("AGG11 \(method) mir, \(label): \(run.status) \(run.objectiveValue ?? .nan); oracle \(reference?.objective ?? .nan)")
            }
        }
    }

    /// The point the tree refuses with M1 (read from the search, by a print added for a run
    /// in the review's copy and taken out again): the node LP's x = (1, 1.99999997377853, 2,
    /// 1, 1, 3.11005173465037, 0, 0, −1.21617088831694) on the path x2 in [2, 2], rounded to
    /// x1 = 2. It lies inside the model's own bounds and inside M1's bounds; the incumbent
    /// rule refuses it on the rows of the model as given, which M1 does not change: the
    /// refusal is the rows', not M1's (the session's reading of item 48 holds here).
    ///
    /// (Brought up to date in PRE-22.5, 2026-12-20: M1's bounds are read from the default
    /// presolve without the rules P2, P3 and P4, which change bounds in this mode since
    /// then, M2 of §7.3; P2 frees sides of rows, so "the rows are the model's" holds of
    /// that run. What the default run leaves is asserted at the end.)
    @Test func thePointTheTreeRefusesIsRefusedByTheRowsAsGiven() {
        let lp = MIRCutTests.aggregationModel(11)
        let m2: Rules = [.redundantRows, .forcingRows, .dominatedColumns]
        let pre = Presolve.run(
            lp, tolerances: Simplex(.primal).searchTolerances, mode: .boundsOnly,
            options: .init(rules: Rules.all.subtracting(m2)))
        let rounded = [1.0, 2.0, 2.0, 1.0, 1.0, 3.1100517346503684, 0.0, 0.0, -1.2161708883169402]
        #expect((0..<lp.n).allSatisfy { rounded[$0] >= lp.xl[$0] && rounded[$0] <= lp.xu[$0] }, "inside the bounds as given")
        #expect((0..<lp.n).allSatisfy { rounded[$0] >= pre.reduced.xl[$0] && rounded[$0] <= pre.reduced.xu[$0] }, "inside M1's bounds")
        #expect(lp.a == pre.reduced.a && lp.rl == pre.reduced.rl && lp.ru == pre.reduced.ru, "the rows are the model's")
        #expect(!IncumbentRule.admits(rounded, on: lp, feasibility: 1e-7), "the rows as given refuse it")
        let tightened = lp.withColumnBounds(xl: pre.reduced.xl, xu: pre.reduced.xu)
        #expect(!IncumbentRule.admits(rounded, on: tightened, feasibility: 1e-7))
        // The default run: the entries are the model's, and a side of a row is the model's
        // or has been freed.
        let byDefault = Presolve.run(lp, tolerances: Simplex(.primal).searchTolerances, mode: .boundsOnly)
        #expect(byDefault.outcome == .reduced && lp.a == byDefault.reduced.a)
        #expect((0..<lp.m).allSatisfy { byDefault.reduced.rl[$0] == lp.rl[$0] || byDefault.reduced.rl[$0] == -.infinity })
        #expect((0..<lp.m).allSatisfy { byDefault.reduced.ru[$0] == lp.ru[$0] || byDefault.reduced.ru[$0] == .infinity })
        print(
            "AGG11 default run: P2 fired \(byDefault.statistics.fired(.redundantRows)), P3 \(byDefault.statistics.fired(.forcingRows)),",
            "P4 \(byDefault.statistics.fired(.dominatedColumns)); rl \(byDefault.reduced.rl), ru \(byDefault.reduced.ru);",
            "bounds \(Array(zip(byDefault.reduced.xl, byDefault.reduced.xu)));",
            "the rounded point inside them: \((0..<lp.n).allSatisfy { rounded[$0] >= byDefault.reduced.xl[$0] && rounded[$0] <= byDefault.reduced.xu[$0] })")
    }
}
