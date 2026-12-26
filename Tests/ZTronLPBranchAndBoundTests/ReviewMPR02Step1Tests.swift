// The code review of step MPR-02.1 (the parameter `BranchAndBound.presolve`, specification
// v0.2 §7.7), on the package after step MPR-02.7. Findings are bare failing tests; the
// confirmations pin what was checked and found sound that the group's tests do not pin.
// Target: ZTronLPBranchAndBoundTests.

import Foundation
import Testing
import ZTronLPCore
import ZTronLPNumerics
import ZTronLPSimplex
import ZTronLPTestSupport
@testable import ZTronLPBranchAndBound

/// The models of the review.
enum ReviewMPR02Step1Models {
    /// Four columns, the fixed one in the middle: x0 integer in [0, 3], x1 integer fixed at
    /// 2 with the cost 5, x2 integer in [0, 3], x3 continuous in [0, 1]; rows
    /// x0 + x1 + x2 ≤ 6.5, −x0 + x2 ≤ 1, x0 + 2·x2 + x3 ≤ 7.5. Maximized with the costs
    /// (1, 5, 2, 0.5): the optimum is 16.5 at (2, 2, 2, 1); minimized with (−1, 5, −2, −0.5):
    /// 3.5 at the same point (the fixed column adds 10 under both senses). The LP relaxation
    /// is fractional (x0 = 1.75, x2 = 2.75 before x3), so the tree branches. The presolve of
    /// `.reduce` removes column 1, whose cost times its value goes into the reduced
    /// problem's constant.
    static func middleColumnFixed(_ sense: ObjectiveSense) -> CompiledLP {
        let entries: [(row: Int, col: Int, value: Double)] = [
            (0, 0, 1), (0, 1, 1), (0, 2, 1),
            (1, 0, -1), (1, 2, 1),
            (2, 0, 1), (2, 2, 2), (2, 3, 1),
        ]
        // `CompiledLP.c` is the minimization form: a maximization stores the costs negated.
        let c: [Double] = sense == .maximize ? [-1, -5, -2, -0.5] : [-1, 5, -2, -0.5]
        return CompiledLP(
            a: SparseCSC.fromTriplets(rows: 3, cols: 4, entries), c: c, sense: sense,
            xl: [0, 2, 0, 0], xu: [3, 2, 3, 1], rl: [-.infinity, -.infinity, -.infinity], ru: [6.5, 1, 7.5],
            integerColumns: [0, 1, 2])
    }

    static func optimum(_ sense: ObjectiveSense) -> Double { sense == .maximize ? 16.5 : 3.5 }

    static func bits(_ x: [Double]?) -> String { ReducedSearchModels.bits(x) }
    static func bits(_ x: Double?) -> String { x.map { String($0.bitPattern, radix: 16) } ?? "nil" }
}

/// The sizes of the problems a search hands to `makeWorker`.
final class WorkerSizeLog: @unchecked Sendable {
    private let lock = NSLock()
    private var sizes: [(n: Int, m: Int)] = []

    func record(n: Int, m: Int) {
        lock.lock()
        sizes.append((n, m))
        lock.unlock()
    }

    var recorded: [(n: Int, m: Int)] {
        lock.lock()
        defer { lock.unlock() }
        return sizes
    }
}

/// The primal simplex as a user-defined node engine that records what it is handed.
struct SizeRecordingEngine: NodeLPStrategy {
    typealias State = Basis
    typealias Worker = SimplexEngine

    let inner = Simplex(.primal)
    let log: WorkerSizeLog

    func solve(_ problem: CompiledLP, context: SolveContext) async throws -> SimplexAnalysis {
        try await inner.solve(problem, context: context)
    }

    func makeWorker(lp: CompiledLP, context: SolveContext) -> SimplexEngine {
        log.record(n: lp.n, m: lp.m)
        return inner.makeWorker(lp: lp, context: context)
    }

    func solveRoot(_ w: inout SimplexEngine, gate: inout WorkGate) async throws -> NodeLPResult<Basis> {
        try await inner.solveRoot(&w, gate: &gate)
    }

    func solveNode(
        _ w: inout SimplexEngine, changes: [BoundChange], parent: Basis, cutoff: Double?, iterationLimit: Int,
        gate: inout WorkGate
    ) async throws -> NodeLPResult<Basis> {
        try await inner.solveNode(
            &w, changes: changes, parent: parent, cutoff: cutoff, iterationLimit: iterationLimit, gate: &gate)
    }

    func rootAnalysis(_ result: NodeLPResult<Basis>, worker: borrowing SimplexEngine) -> SimplexAnalysis {
        inner.rootAnalysis(result, worker: worker)
    }
}

@Suite("Review MPR-02.1: findings")
struct ReviewMPR02Step1FindingTests {
    /// Finding 1 (medium, doc comments). `NodeLPStrategy.swift`, lines 7–8, the convention
    /// every engine is written to: "`lp` is the problem branch and bound hands to
    /// `makeWorker` (its own working copy, in the original column space)". With
    /// `presolve: .reduce` the worker gets the reduced problem (§7.7, by design): on
    /// `middleColumnFixed` 3 columns (and 3 rows), not the model's 4 columns: off by 1.
    /// The same false sentence is in `TreeSearch.isFeasible` (TreeSearch.swift 462–464: "the
    /// problem after the bounds-only presolve … every row and column is there"). Red until
    /// the two sentences name the reduced problem of `.reduce`; then this test turns into a
    /// confirmation of the new wording (the worker's problem is `rootPresolve(...).reduced`).
    @Test func theWorkerIsHandedTheProblemInTheOriginalColumnSpace() async throws {
        let lp = ReviewMPR02Step1Models.middleColumnFixed(.maximize)
        let log = WorkerSizeLog()
        let strategy = BranchAndBound(engine: SizeRecordingEngine(log: log), presolve: .reduce, deterministic: true)
        _ = try await strategy.solve(lp)
        let sizes = log.recorded
        #expect(!sizes.isEmpty, "no worker was made")
        for size in sizes {
            #expect(
                size.n == lp.n && size.m == lp.m,
                "makeWorker was handed \(size.n) columns and \(size.m) rows; the original column space has \(lp.n) columns and \(lp.m) rows")
        }
    }
}

@Suite("Review MPR-02.1: confirmations")
struct ReviewMPR02Step1ConfirmationTests {
    static let gap = Gap(relative: 1e-9, absolute: 1e-9)
    static let presolvedRootWarning = "the root analysis describes the presolved relaxation"

    /// Everything a caller reads of one answer, as bits: no mode named and `.boundsOnly`
    /// named must give the same string.
    static func fingerprint<Root: SolutionAnalysis>(_ a: BranchAndBoundAnalysis<Root>) -> String {
        let history = a.incumbentHistory.map { "\(ReviewMPR02Step1Models.bits($0.objective))@\($0.node)/\($0.source)" }
        let basis = a.finalBasis.map { "\($0.status.map(\.rawValue))|\($0.basic)" } ?? "nil"
        return [
            "\(a.status)", ReviewMPR02Step1Models.bits(a.objectiveValue), ReviewMPR02Step1Models.bits(a.bound),
            ReviewMPR02Step1Models.bits(a.gap), ReviewMPR02Step1Models.bits(a.primal), "\(a.warnings)",
            "\(a.nodesProcessed)/\(a.nodesOpen)/\(a.lpIterations)/\(a.incumbents)", "\(history)",
            ReviewMPR02Step1Models.bits(a.root.primal), ReviewMPR02Step1Models.bits(a.root.dual),
            ReviewMPR02Step1Models.bits(a.root.reducedCosts), ReviewMPR02Step1Models.bits(a.root.objectiveValue), basis,
        ].joined(separator: " ; ")
    }

    /// The default argument of both initializers is `.boundsOnly` in what the search does,
    /// not only in the stored property: with no mode named and with `.boundsOnly` named the
    /// answers agree in every field a caller reads (status, objective, bound and gap to the
    /// bit, the point, warnings, counts, the incumbent history without its clock, the root's
    /// point, duals, reduced costs and objective, `finalBasis`), with the primal simplex
    /// through the convenience initializer and the dual simplex through the generic one. The
    /// root keeps its duals and no "presolved relaxation" warning is given. Kills the mutants
    /// "default `.reduce`" of either initializer through the search itself.
    @Test func noModeNamedIsBoundsOnlyInEveryField() async throws {
        let models: [(String, CompiledLP)] = [
            ("small(7)", ReducedSearchModels.small(7)), ("small(12)", ReducedSearchModels.small(12)),
            ("middleColumnFixed(max)", ReviewMPR02Step1Models.middleColumnFixed(.maximize)),
            ("randomMILP(6, 20, 9)", InstanceGenerator.randomMILP(rows: 6, columns: 20, seed: 9, integerFraction: 0.7, upper: 3)),
        ]
        for (name, lp) in models {
            let unnamedPrimal = try await BranchAndBound(deterministic: true).solve(lp)
            let namedPrimal = try await BranchAndBound(presolve: .boundsOnly, deterministic: true).solve(lp)
            #expect(Self.fingerprint(unnamedPrimal) == Self.fingerprint(namedPrimal), "\(name), primal: \(Self.fingerprint(unnamedPrimal)) against \(Self.fingerprint(namedPrimal))")
            let unnamedDual = try await BranchAndBound(engine: Simplex(.dual), deterministic: true).solve(lp)
            let namedDual = try await BranchAndBound(engine: Simplex(.dual), presolve: .boundsOnly, deterministic: true).solve(lp)
            #expect(Self.fingerprint(unnamedDual) == Self.fingerprint(namedDual), "\(name), dual: \(Self.fingerprint(unnamedDual)) against \(Self.fingerprint(namedDual))")
            for (label, a) in [("primal", unnamedPrimal), ("dual", unnamedDual)] {
                #expect(a.root.dual?.count == lp.m && a.root.primal?.count == lp.n, "\(name), \(label): the default root lost its shape")
                #expect(!a.warnings.contains(Self.presolvedRootWarning), "\(name), \(label): the default says \(a.warnings)")
            }
        }
    }

    /// A column removed in the middle (index 1 of 4), under maximization and minimization,
    /// through both initializers: `.reduce` reaches the search from each (the root analysis
    /// is the presolved one, with the warning), the point has the model's 4 values with the
    /// removed column at its value 2, and every number a user sees carries the constant 10 of
    /// the removed column: `objectiveValue` is the model's optimum and the model's objective
    /// at the point; `bound` and `gap` are those of `.boundsOnly` to 1e-9, and the bound lies
    /// on the right side of the objective for the sense (above it for a maximization); the
    /// last entry of `incumbentHistory` is the objective, the entries improve in the model's
    /// sense; every `.boundImproved` event lies on the right side of the optimum, every
    /// `.newIncumbent` on the other.
    @Test func aColumnRemovedInTheMiddleUnderBothSensesAndBothInitializers() async throws {
        for sense in [ObjectiveSense.maximize, .minimize] {
            let lp = ReviewMPR02Step1Models.middleColumnFixed(sense)
            let optimum = ReviewMPR02Step1Models.optimum(sense)
            let pre = BranchAndBound(presolve: .reduce).rootPresolve(lp, tolerances: Simplex(.primal).searchTolerances)
            #expect(!pre.columnOrigin.contains(1) && pre.reduced.n < lp.n, "\(sense): the presolve keeps columns \(pre.columnOrigin)")
            let plain = try await BranchAndBound(gap: Self.gap, deterministic: true).solve(lp)
            #expect(plain.status == .optimal && abs((plain.objectiveValue ?? .nan) - optimum) <= 1e-9, "\(sense), .boundsOnly: \(plain.status), \(String(describing: plain.objectiveValue))")

            let maximize = sense == .maximize
            typealias Run = (SolveContext) async throws -> BranchAndBoundAnalysis<SimplexAnalysis>
            let runs: [(String, Run)] = [
                ("convenience, primal", { context in
                    try await BranchAndBound(presolve: .reduce, gap: Self.gap, deterministic: true).solve(lp, context: context)
                }),
                ("generic, dual", { context in
                    try await BranchAndBound(engine: Simplex(.dual), presolve: .reduce, gap: Self.gap, deterministic: true).solve(lp, context: context)
                }),
            ]
            for (label, run) in runs {
                let tap = EventTap()
                var context = SolveContext()
                context.progress = tap.callback
                let a = try await run(context)
                let events = await tap.finish()
                let tag = "\(sense), \(label)"
                #expect(a.warnings.contains(Self.presolvedRootWarning) && a.root.dual == nil, "\(tag): the search did not run on the reduced problem: \(a.warnings)")
                #expect(a.status == .optimal, "\(tag): \(a.status)")
                guard let x = a.primal, x.count == lp.n, let objective = a.objectiveValue, let bound = a.bound else {
                    Issue.record("\(tag): no point of \(lp.n) values, objective or bound: \(a.status), \(String(describing: a.primal))")
                    continue
                }
                #expect(x[1] == 2, "\(tag): the removed column is \(x[1])")
                #expect(abs(objective - optimum) <= 1e-9 && abs(objective - lp.objective(at: x)) <= 1e-9, "\(tag): objective \(objective), optimum \(optimum), at the point \(lp.objective(at: x))")
                #expect(abs(bound - (plain.bound ?? .nan)) <= 1e-9, "\(tag): bound \(bound), .boundsOnly \(String(describing: plain.bound))")
                #expect(abs((a.gap ?? .nan) - (plain.gap ?? .nan)) <= 1e-9, "\(tag): gap \(String(describing: a.gap)), .boundsOnly \(String(describing: plain.gap))")
                #expect(maximize ? bound >= objective - 1e-9 : bound <= objective + 1e-9, "\(tag): bound \(bound) on the wrong side of \(objective)")
                let history = a.incumbentHistory.map(\.objective)
                #expect(abs((history.last ?? .nan) - objective) <= 1e-9, "\(tag): history \(history), objective \(objective)")
                for (earlier, later) in zip(history, history.dropFirst()) {
                    #expect(maximize ? later > earlier : later < earlier, "\(tag): the history does not improve: \(history)")
                }
                var bounds = 0, incumbents = 0
                for event in events {
                    if case .boundImproved(let value, _) = event {
                        bounds += 1
                        #expect(maximize ? value >= optimum - 1e-9 : value <= optimum + 1e-9, "\(tag): a bound event carries \(value), optimum \(optimum)")
                    }
                    if case .newIncumbent(let value, _, _) = event {
                        incumbents += 1
                        #expect(maximize ? value <= optimum + 1e-9 : value >= optimum - 1e-9, "\(tag): an incumbent event carries \(value), optimum \(optimum)")
                    }
                }
                #expect(incumbents == history.count && incumbents > 0, "\(tag): \(incumbents) incumbent events, history \(history.count)")
                _ = bounds
            }
        }
    }
}
