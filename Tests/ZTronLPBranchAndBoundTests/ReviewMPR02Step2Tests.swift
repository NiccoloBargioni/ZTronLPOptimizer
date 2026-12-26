// The code review of step MPR-02.2 (specification v0.2 §7.7: `search` with `presolve: .reduce`
// runs the tree, the workers and the heuristics on `pre.reduced`, and the answer's `primal` is
// the incumbent through `expandPrimal`). Reviewer: Opus 5.5 · high, this step alone.
// Target: ZTronLPBranchAndBoundTests.
//
// `ReviewMPR02Step2FindingTests` holds one bare failing test per finding (D1 to D4 of the
// review's report). D1 to D3 are sentences of doc comments: each test reads the source file and
// fails while the stale words stand, so a rewording turns it green without a change to the test
// (the pattern of `PRE12FindingTests`). D4 cannot be observed through a search today (the rule
// it is about does nothing until group MPR-03), so its test reads the lines that build the
// rule set. `ReviewMPR02Step2ConfirmationTests` holds what was checked and found
// sound that the group's own tests do not pin, and the tests that kill the mutants of this
// step's code that the group's tests let pass: `theReducingRunReadsTheEnginesTolerances`
// (`rootPresolve`'s `.reduce` branch at `Tolerances.default`) and
// `anInfeasibleReducingPresolveLeavesTheSearchOnTheProblemAsGiven` (`reducing ? pre : nil`),
// both run against the 18 tests of `ReducedSearchTests`, which passed them
// (`step2/scratch/mutants-m4-m5.log` of the review).

import Foundation
import Testing
import ZTronLPCore
import ZTronLPInteriorPoint
import ZTronLPNumerics
import ZTronLPSimplex
import ZTronLPTestSupport
@testable import ZTronLPBranchAndBound

private let inf = Double.infinity

/// maximize 3·x0 + 5·x1 + 4·x2 over integers, x0, x2 in [0, 3], x1 fixed at 2, with the rows
/// 2·x0 + x1 + 3·x2 ≤ 9.5 and x0 + x2 ≥ 1. The presolve of `.reduce` removes the fixed column
/// in the middle (constant 10): the reduced problem is 2·x0 + 3·x2 ≤ 7.5 over its columns 0 and
/// 2. Its LP optimum is x0 = 3, x2 = 0.5 (21 with the constant), so the search branches; the
/// integer optimum is x0 = 2, x2 = 1: 20 at (2, 2, 1), and no other point reaches 20.
private func middleColumnFixed() -> CompiledLP {
    denseMIP(
        c: [3, 5, 4], rows: [[2, 1, 3], [1, 0, 1]], rl: [-inf, 1], ru: [9.5, inf],
        xl: [0, 2, 0], xu: [3, 2, 3], integer: [0, 1, 2], sense: .maximize)
}

/// min −x − 0.001·y with x integer in [0, 1], y continuous in [0, 1], and the row
/// x + y ≤ 1 − 5e-7 (the model of `ScaledSearchToleranceFindingTests` with a cost on y, so
/// that no rule removes y and the row stays a row of two columns). Rule M1 reads
/// x ≤ 1 − 5e-7 and rounds it inward with the snap of the feasibility tolerance
/// (`boundTighteningSnap`): at 1e-7 (the default) to 0, at 1e-6
/// (`Tolerances().scaled(by: 10)`) to 1. (Without the cost P4 fixes y, the row becomes a
/// singleton, and rule 6 rounds with `integerSnap` whatever the tolerances: the known class of
/// §13.17 item 42, seen by the review of MPR-01, not this step's.)
private func nearlyIntegralRowWithACostedNeighbour() -> CompiledLP {
    denseMIP(c: [-1, -1e-3], rows: [[1, 1]], rl: [-inf], ru: [1 - 5e-7], xu: [1, 1], integer: [0])
}

/// min −x − y with x integer in [0, 1], y continuous in [0, 1], and the row
/// 0.05·x + y ≤ 0.05 − 2e-8: rule M1 reads x ≤ 1 − 4e-7, which the column's reading rounds to
/// 0 and the row's reading leaves at 1 (x = 1, y = 0 misses the row by 2e-8, which the incumbent
/// rule admits). y has a cost, so no rule removes it or the row.
private func smallCoefficientWithACostedNeighbour() -> CompiledLP {
    denseMIP(c: [-1, -1], rows: [[0.05, 1]], rl: [-inf], ru: [0.05 - 2e-8], xu: [1, 1], integer: [0])
}

/// The text of a source file of the package this test file belongs to.
private func source(_ path: String) throws -> String {
    let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent()
    return try String(contentsOf: root.appendingPathComponent(path), encoding: .utf8)
}

/// The fragments of `fragments` that `text` holds.
private func present(_ fragments: [String], in text: String) -> [String] {
    fragments.filter { text.contains($0) }
}

@Suite("Review of MPR-02.2: findings")
struct ReviewMPR02Step2FindingTests {
    /// D1 (medium). The header of `NodeLPStrategy.swift` says that the `lp` branch and bound
    /// hands to `makeWorker` is in the original column space; with `presolve: .reduce` it is
    /// the reduced problem (other columns and rows, a constant for the removed columns). And
    /// `Presolve.Mode.boundsOnly` says "Branch and bound uses this", true of the default only.
    /// What should hold: neither sentence stands as it is. Red while both fragments are there.
    @Test func theNodeEngineContractNamesTheColumnSpaceOfTheReducedSearch() throws {
        var stale = present(["(its own working copy, in the original column space)"], in: try source("Sources/ZTronLPBranchAndBound/NodeLPStrategy.swift"))
        stale += present(["row and column, so indices are unchanged. Branch and bound uses this: its node"], in: try source("Sources/ZTronLPCore/Model/Presolve.swift"))
        #expect(stale.isEmpty, "stale sentences: \(stale)")
    }

    /// D2 (medium). `BranchAndBound.boundTighteningTolerance` is documented as the way the root
    /// presolve's M1 reads the tolerance, and `rootPresolve` says the option "is handed on in
    /// both" modes; mode `.reduceMILP` never reads it, so `.row` with `.reduce` is `.column`
    /// (`theRowReadingOfM1IsNotReadByTheReducingRun`: −0.04999998 against −1 with
    /// `.boundsOnly`). What should hold: both doc comments say that `.reduce` does not read it.
    /// Red while the two fragments stand.
    @Test func theDocOfTheToleranceSwitchSaysThatReduceDoesNotReadIt() throws {
        let stale = present([
            "/// How the root presolve's rule M1 reads the tolerance\n",
            "`Rules.milp`. `boundTighteningTolerance` is handed on in both.",
        ], in: try source("Sources/ZTronLPBranchAndBound/BranchAndBound.swift"))
        #expect(stale.isEmpty, "stale sentences: \(stale)")
    }

    /// D3 (low). The first sentence of the doc of `BranchAndBound.presolveRules` says that the
    /// root presolve is a run in mode `.boundsOnly`; with `.reduce` it is one of `.reduceMILP`
    /// (the paragraph's last sentence). What should hold: the first sentence names both modes.
    @Test func theFirstSentenceOfPresolveRulesNamesBothModes() throws {
        let stale = present(
            ["/// The rules of the root presolve, a run in mode `.boundsOnly` at the engine's tolerances:"],
            in: try source("Sources/ZTronLPBranchAndBound/BranchAndBound.swift"))
        #expect(stale.isEmpty, "stale sentences: \(stale)")
    }

    /// D4 (low, dormant). Under `presolve: .reduce` the rule set is
    /// `Rules.milp.subtracting(Rules.all.subtracting(presolveRules))`: `.doubletonEquations`
    /// is in `milp` and not in `all`, so no `presolveRules` takes it out, `[]` included. What
    /// should hold: `presolveRules: []` leaves no rule of `Rules.milp` on. Not observable
    /// through a search today (the member has no rule behind it until group MPR-03, so
    /// `statistics.fired(.doubletonEquations)` is 0 whatever the set); the nearest red test
    /// reads the two lines that build the set, and goes green when they change.
    @Test func noRuleOfMILPStaysOnWhenTheCallerSwitchesEveryRuleOff() throws {
        let stale = present([
            "let switchedOff = Presolve.Options.Rules.all.subtracting(presolveRules)",
            "rules: Presolve.Options.Rules.milp.subtracting(switchedOff),",
        ], in: try source("Sources/ZTronLPBranchAndBound/BranchAndBound.swift"))
        #expect(stale.count < 2, "the set is built as milp less (all less presolveRules): \(stale)")
    }
}

@Suite("Review of MPR-02.2: confirmations")
struct ReviewMPR02Step2ConfirmationTests {
    static let gap = Gap(relative: 1e-9, absolute: 1e-9)

    /// A column removed in the middle of the problem (index 1 of 3): the tree branches on the
    /// reduced columns 0 and 1 (the model's 0 and 2), and the answer's point puts every value
    /// back in its own place, under maximisation, with each node engine, with cuts, and with
    /// four workers. The objective and the bound carry the constant (10) and the bound is not
    /// below the objective (a maximisation).
    @Test func aColumnRemovedInTheMiddleComesBackInItsPlace() async throws {
        let lp = middleColumnFixed()
        let pre = BranchAndBound(presolve: .reduce).rootPresolve(lp, tolerances: Simplex(.primal).searchTolerances)
        #expect(pre.outcome == .reduced)
        #expect(pre.columnOrigin == [0, 2], "the reduced problem keeps the columns \(pre.columnOrigin)")
        #expect(pre.reduced.c0 == -10, "the reduced constant (internal, minimisation form) is \(pre.reduced.c0)")

        var four = SolveContext()
        four.threads = 4
        let runs: [(String, SolveContext, BranchAndBound<Simplex>)] = [
            ("primal", SolveContext(), BranchAndBound(engine: Simplex(.primal), presolve: .reduce, gap: Self.gap, deterministic: true)),
            ("dual", SolveContext(), BranchAndBound(engine: Simplex(.dual), presolve: .reduce, gap: Self.gap, deterministic: true)),
            ("primal, cuts", SolveContext(), BranchAndBound(cuts: .default, presolve: .reduce, gap: Self.gap, deterministic: true)),
            ("primal, four workers", four, BranchAndBound(presolve: .reduce, gap: Self.gap)),
            ("dual, no heuristics", SolveContext(), BranchAndBound(engine: Simplex(.dual), heuristics: .none, presolve: .reduce, gap: Self.gap, deterministic: true)),
        ]
        for (name, context, search) in runs {
            let answer = try await search.solve(lp, context: context)
            #expect(answer.status == .optimal, "\(name): \(answer.status)")
            #expect(abs((answer.objectiveValue ?? .nan) - 20) <= 1e-9, "\(name): objective \(String(describing: answer.objectiveValue))")
            let point = answer.primal ?? []
            #expect(point.count == 3 && zip(point, [2.0, 2, 1]).allSatisfy { abs($0 - $1) <= 1e-9 }, "\(name): point \(point)")
            if let bound = answer.bound {
                #expect(bound >= 20 - 1e-9 && bound <= 21 + 1e-9, "\(name): bound \(bound)")
            }
            #expect(answer.nodesProcessed >= 1)
        }
        let interior = try await BranchAndBound(engine: InteriorPoint(), presolve: .reduce, gap: Self.gap, deterministic: true).solve(lp)
        #expect(interior.status == .optimal, "interior point: \(interior.status)")
        #expect(abs((interior.objectiveValue ?? .nan) - 20) <= 1e-9, "interior point: \(String(describing: interior.objectiveValue))")
        #expect(interior.primal?.count == 3 && interior.primal?[1] == 2, "interior point: \(interior.primal ?? [])")
    }

    /// The family of the step's test beyond what that test runs (one deterministic primal
    /// engine, no cuts): the dual engine, four workers in the default non-deterministic search,
    /// the interior point on the first twelve, at the gap 1e-9, and cuts (`.default`) at the
    /// default gap. Each answer of `.reduce` has the status of `.boundsOnly` under the same
    /// settings and its objective (1e-9; with cuts, within the default gap), a point of the
    /// model's columns with whole values on the integer columns and `maxViolation` at most
    /// 1e-9 (with cuts, at most the incumbent rule's 1e-7: the loop's rows are met within it),
    /// and a bound on the right side of its objective. (At the gap 1e-9 with cuts, seed 12
    /// ends `.feasible(stoppedBy: .searchExhausted)` under `.boundsOnly` with a gap of 1.5e-9
    /// and `.optimal` under `.reduce`, both at a point 3.7e-8 off a row and 3e-8 above the
    /// optimum 20.153846153846153 of the maximisation: the cut loop's, in either mode.)
    @Test func theFamilyAgreesWithCutsWorkersAndTheOtherEngines() async throws {
        var four = SolveContext()
        four.threads = 4
        let tight = Self.gap
        let loose = Gap(relative: 1e-4, absolute: 1e-6)
        var compared = 0
        for seed in 0..<ReducedSearchTests.familyCount {
            let lp = ReducedSearchModels.small(seed)
            var pairs: [(String, SolveContext, Double, any SolveStrategyPair)] = [
                ("dual", SolveContext(), 1e-9, Pair(engine: Simplex(.dual), cuts: .none, gap: tight, deterministic: true)),
                ("cuts", SolveContext(), 1e-7, Pair(engine: Simplex(.primal), cuts: .default, gap: loose, deterministic: true)),
                ("four workers", four, 1e-9, Pair(engine: Simplex(.primal), cuts: .none, gap: tight, deterministic: false)),
            ]
            if seed < 12 {
                pairs.append(("interior point", SolveContext(), 1e-9, Pair(engine: InteriorPoint(), cuts: .none, gap: tight, deterministic: true)))
            }
            for (name, context, within, pair) in pairs {
                let (a, b) = try await pair.both(lp, context: context)
                compared += 1
                #expect(a.status == b.status, "seed \(seed), \(name): .reduce \(a.status), .boundsOnly \(b.status)")
                guard let za = a.objective, let zb = b.objective, let x = a.primal else {
                    Issue.record("seed \(seed), \(name): no point: .reduce \(a.status), .boundsOnly \(b.status)")
                    continue
                }
                let agree = within == 1e-9 ? 1e-9 : loose.slack(for: zb)
                #expect(abs(za - zb) <= agree, "seed \(seed), \(name): \(za) with .reduce, \(zb) with .boundsOnly")
                #expect(x.count == lp.n, "seed \(seed), \(name): \(x.count) values for \(lp.n) columns")
                guard x.count == lp.n else { continue }
                let violation = lp.maxViolation(at: x)
                #expect(violation.bounds <= within && violation.rows <= within, "seed \(seed), \(name): \(violation)")
                for column in lp.integerColumns {
                    #expect(x[Int(column)] == x[Int(column)].rounded(), "seed \(seed), \(name): column \(column) is \(x[Int(column)])")
                }
                if let bound = a.bound {
                    let wrongSide = lp.sense == .minimize ? bound - za : za - bound
                    #expect(wrongSide <= 1e-9, "seed \(seed), \(name): bound \(bound), objective \(za), \(lp.sense)")
                }
            }
        }
        #expect(compared == 3 * Int(ReducedSearchTests.familyCount) + 12)
    }

    /// The tolerances of the reducing run are the engine's (the author's open choice 6), and
    /// the search hands them on. Over `Simplex(tolerances: Tolerances().scaled(by: 10))` the
    /// point x = 1, y = 0 misses the row by 5e-7, within the engine's 1e-6: `.boundsOnly`
    /// answers −1 there, and so does `.reduce`. The row's literal call (`Presolve.run` at the
    /// default tolerances) fixes x at 0 (and solves the model), and a search on that answers
    /// −0.001·(1 − 5e-7): the cost of the other reading. Kills the mutant in which
    /// `rootPresolve`'s `.reduce` branch runs at `Tolerances.default` (the step's tests hand
    /// it the default tolerances, so they cannot).
    @Test(arguments: [Simplex.Method.primal, .dual])
    func theReducingRunReadsTheEnginesTolerances(_ method: Simplex.Method) async throws {
        let scaled = Tolerances().scaled(by: 10)
        let lp = nearlyIntegralRowWithACostedNeighbour()
        let reducing = BranchAndBound(engine: Simplex(method, tolerances: scaled), heuristics: .none, presolve: .reduce, deterministic: true)
        let pre = reducing.rootPresolve(lp, tolerances: scaled)
        let literal = Presolve.run(lp, mode: .reduceMILP, options: .init(rules: .milp))
        #expect(pre.columnOrigin == [0, 1] && pre.reduced.xu == [1, 1], "at the engine's tolerances x keeps the bound 1: \(pre.reduced.xu), \(pre.columnOrigin)")
        #expect(literal.outcome == .solved && literal.expandPrimal([])[0] == 0, "at the default tolerances x is fixed at 0: \(literal.outcome)")

        let a = try await reducing.solve(lp)
        let b = try await BranchAndBound(engine: Simplex(method, tolerances: scaled), heuristics: .none, deterministic: true).solve(lp)
        #expect(b.status == .optimal && b.objectiveValue == -1, "\(method), .boundsOnly: \(b.status), \(String(describing: b.objectiveValue))")
        #expect(a.status == b.status, "\(method), .reduce: \(a.status)")
        #expect(a.objectiveValue == b.objectiveValue, "\(method), .reduce: \(String(describing: a.objectiveValue))")
        #expect(a.primal?.first == 1, "\(method), .reduce: \(a.primal ?? [])")
    }

    /// The objective step is read on the reduced problem (`objectiveStep(of: lp)`), which can
    /// have one where the problem as given has none: a continuous column with a cost, fixed at
    /// 0.5, leaves it with the constant 0.35 and whole costs only. The tree's cutoff is the
    /// incumbent less one step, a difference, so the constant off the lattice of the steps
    /// does not matter: min 2·x0 + 3·x1 + 0.7·y with 2·x0 + 3·x1 + y ≥ 7.5 over x in [0, 5]²
    /// integer and y = 0.5 has the optimum 7.35 at (2, 1, 0.5) in both modes.
    @Test func anObjectiveStepThatOnlyTheReducedProblemHasKeepsTheOptimum() async throws {
        let lp = denseMIP(
            c: [2, 3, 0.7], rows: [[2, 3, 1]], rl: [7.5], ru: [inf], xl: [0, 0, 0.5], xu: [5, 5, 0.5], integer: [0, 1])
        let pre = BranchAndBound(presolve: .reduce).rootPresolve(lp, tolerances: Simplex(.primal).searchTolerances)
        #expect(pre.columnOrigin == [0, 1], "kept \(pre.columnOrigin)")
        #expect(BranchAndBound<Simplex>.objectiveStep(of: lp) == 0 && BranchAndBound<Simplex>.objectiveStep(of: pre.reduced) == 1)
        #expect(abs(pre.reduced.c0 - 0.35) <= 1e-15, "constant \(pre.reduced.c0)")
        for heuristics in [Heuristics.default, .none] {
            let a = try await BranchAndBound(heuristics: heuristics, presolve: .reduce, gap: Self.gap, deterministic: true).solve(lp)
            let b = try await BranchAndBound(heuristics: heuristics, gap: Self.gap, deterministic: true).solve(lp)
            #expect(a.status == .optimal && b.status == .optimal, ".reduce \(a.status), .boundsOnly \(b.status)")
            #expect(abs((a.objectiveValue ?? .nan) - 7.35) <= 1e-12 && abs((b.objectiveValue ?? .nan) - 7.35) <= 1e-12, ".reduce \(String(describing: a.objectiveValue)), .boundsOnly \(String(describing: b.objectiveValue))")
            #expect((a.bound ?? .infinity) <= 7.35 + 1e-12, "bound \(String(describing: a.bound))")
        }
    }

    /// A reducing presolve that finds the model infeasible reduces nothing for the search
    /// (`reduction` is `nil`, the step's comment): the search runs on the problem as given,
    /// as `.boundsOnly` does, its root analysis is that problem's and is not put through the
    /// infeasible presolve's maps, and the answer has the one warning of an infeasible presolve
    /// and not the warning of a root that describes a presolved relaxation. Kills the mutant
    /// `reducing ? pre : nil` (the step's tests and the group's let it pass).
    @Test func anInfeasibleReducingPresolveLeavesTheSearchOnTheProblemAsGiven() async throws {
        let lp = ReducedSearchModels.presolveInfeasible()
        let a = try await BranchAndBound(presolve: .reduce, deterministic: true).solve(lp)
        let b = try await BranchAndBound(deterministic: true).solve(lp)
        #expect(a.status == .infeasible && b.status == .infeasible, ".reduce \(a.status), .boundsOnly \(b.status)")
        #expect(!a.warnings.contains(ReducedRoot.warning), "warnings: \(a.warnings)")
        #expect(a.warnings.count == 1 && a.warnings.first?.hasPrefix("bound tightening found the model infeasible") == true, "warnings: \(a.warnings)")
        #expect(a.root.primal?.count == b.root.primal?.count, "root point: \(String(describing: a.root.primal)) against \(String(describing: b.root.primal))")
        #expect(a.root.primal == b.root.primal)
    }

    /// The switch `boundTighteningTolerance` does not reach the presolve of `.reduce`: mode
    /// `.reduceMILP` reads M1's tolerance in the column's units whatever the option says
    /// (`Presolve.Options.boundTighteningTolerance`, MPR-01.3), so `.row` with `.reduce` is
    /// the reducing run of `.column`, and the search answers as the default reading does
    /// (−(0.05 − 2e-8)), where `.row` with `.boundsOnly` answers −1. Pins what the doc comments
    /// of `BranchAndBound.boundTighteningTolerance` and `rootPresolve` do not say (review
    /// finding D2 of this step: a doc comment, no code).
    @Test func theRowReadingOfM1IsNotReadByTheReducingRun() async throws {
        let lp = smallCoefficientWithACostedNeighbour()
        let tolerances = Simplex(.primal).searchTolerances
        let row = BranchAndBound(presolve: .reduce, boundTighteningTolerance: .row).rootPresolve(lp, tolerances: tolerances)
        let column = BranchAndBound(presolve: .reduce).rootPresolve(lp, tolerances: tolerances)
        #expect(row.outcome == column.outcome && row.columnOrigin == column.columnOrigin && row.rowOrigin == column.rowOrigin)
        #expect(row.reduced.xl == column.reduced.xl && row.reduced.xu == column.reduced.xu, "row \(row.reduced.xu), column \(column.reduced.xu)")
        let keptRow = BranchAndBound(boundTighteningTolerance: .row).rootPresolve(lp, tolerances: tolerances)
        let keptColumn = BranchAndBound().rootPresolve(lp, tolerances: tolerances)
        #expect(keptRow.reduced.xu[0] == 1 && keptColumn.reduced.xu[0] == 0, "bounds-only: row \(keptRow.reduced.xu), column \(keptColumn.reduced.xu)")

        let reduceRow = try await BranchAndBound(heuristics: .none, presolve: .reduce, deterministic: true, boundTighteningTolerance: .row).solve(lp)
        let boundsRow = try await BranchAndBound(heuristics: .none, deterministic: true, boundTighteningTolerance: .row).solve(lp)
        let boundsColumn = try await BranchAndBound(heuristics: .none, deterministic: true).solve(lp)
        #expect(boundsRow.status == .optimal && boundsRow.objectiveValue == -1, "bounds-only, row: \(boundsRow.status), \(String(describing: boundsRow.objectiveValue))")
        #expect(reduceRow.status == .optimal, "reduce, row: \(reduceRow.status)")
        let zc = try #require(boundsColumn.objectiveValue)
        let zr = try #require(reduceRow.objectiveValue)
        #expect(abs(zr - zc) <= 1e-12 && abs(zr - -(0.05 - 2e-8)) <= 1e-12, "reduce with row: \(zr); bounds-only with column: \(zc)")
    }
}

// MARK: - Helpers

/// Two searches on one model under the same settings, `.reduce` and `.boundsOnly`.
private protocol SolveStrategyPair {
    func both(_ lp: CompiledLP, context: SolveContext) async throws -> (Answer, Answer)
}

private struct Answer {
    let status: SolveStatus
    let objective: Double?
    let bound: Double?
    let primal: [Double]?
}

private struct Pair<Engine: NodeLPStrategy>: SolveStrategyPair {
    let engine: Engine
    let cuts: Cuts
    let gap: Gap
    let deterministic: Bool

    func both(_ lp: CompiledLP, context: SolveContext) async throws -> (Answer, Answer) {
        let a = try await BranchAndBound(engine: engine, cuts: cuts, presolve: .reduce, gap: gap, deterministic: deterministic)
            .solve(lp, context: context)
        let b = try await BranchAndBound(engine: engine, cuts: cuts, gap: gap, deterministic: deterministic)
            .solve(lp, context: context)
        return (
            Answer(status: a.status, objective: a.objectiveValue, bound: a.bound, primal: a.primal),
            Answer(status: b.status, objective: b.objectiveValue, bound: b.bound, primal: b.primal))
    }
}
